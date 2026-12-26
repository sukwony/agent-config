#!/usr/bin/env node
// PR 본문을 올린다. 본문이 가리키는 로컬 그림은 GitHub에 올려 그 주소로 바꾼다.
// 사용법: pr-body.mjs <owner/repo> <PR> <본문 파일>
//   그림은 본문에 로컬 절대 경로로 적는다: ![설명](/경로/그림.png) 또는 <img width="260" src="/경로/그림.png">
//   채우지 않은 자리(@@이름@@)나 없는 그림이 있으면 아무것도 올리지 않는다.
//   본문 파일의 경로도 올린 주소로 바꿔 저장하므로, 다시 실행하면 새 그림만 올린다.
//   그림은 gh로 올릴 수 없어 ego-browser(GitHub에 로그인된 브라우저)로 PR의 댓글 칸에 올리고 칸은 비운다.
// 출력 줄: UPLOADED <경로> <주소> | UPDATED <PR 주소> | ERROR <이유>
// 종료 코드: 0 올림, 2 ERROR
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";

function fail(reason) {
  console.log(`ERROR ${reason}`);
  process.exit(2);
}

const [repo, pr, file] = process.argv.slice(2);
if (!file) fail("usage: pr-body.mjs <owner/repo> <pr> <body file>");
let body = readFileSync(file, "utf8");
const blanks = body.match(/@@[^@\s]+@@/g);
if (blanks) fail(`채우지 않은 자리: ${[...new Set(blanks)].join(" ")}`);

const images = [...new Set([...body.matchAll(/!\[[^\]]*\]\((\/[^)]+)\)|<img[^>]*\ssrc="(\/[^"]+)"/g)].map((found) => found[1] ?? found[2]))];
const missing = images.filter((path) => !existsSync(path));
if (missing.length) fail(`없는 그림: ${missing.join(" ")}`);

const upload = (images) => `
const space = await createTaskSpace("PR ${pr} 그림");
try {
  const page = space.page("p1");
  await page.goto("https://github.com/${repo}/pull/${pr}");
  await page.waitForTimeout(3500);
  const written = () => page.evaluate(() => [...document.querySelectorAll("textarea")].map((box) => box.value).find(Boolean) ?? "");
  if (await written()) throw new Error("댓글 칸에 쓰던 글이 있다");
  const links = [];
  for (const path of ${JSON.stringify(images)}) {
    const chooser = page.waitForFileChooser({ timeout: 10000 });
    await page.click("loc=role:button[name='Paste, drop, or click to add files']");
    await (await chooser).setFiles(path);
    let link;
    for (let tries = 0; tries < 60 && !link; tries++) {
      await page.waitForTimeout(500);
      link = (await written()).match(/https:\\/\\/github\\.com\\/user-attachments\\/assets\\/[\\w-]+/)?.[0];
    }
    await page.fill("loc=css:textarea", "");
    await page.waitForTimeout(500);
    if (!link) throw new Error(path + " 올리기 실패");
    links.push(link);
  }
  console.log("LINKS " + JSON.stringify(links));
} finally {
  await space.finish({ keep: [] });
}
`;

if (images.length) {
  const { stdout, stderr } = spawnSync("ego-browser", ["nodejs"], { input: upload(images), encoding: "utf8" });
  const output = `${stdout ?? ""}\n${stderr ?? ""}`;
  const links = JSON.parse(output.match(/^LINKS (.*)$/m)?.[1] ?? "[]");
  if (links.length !== images.length) fail(`그림을 올리지 못했다: ${output.trim().split("\n").slice(-3).join(" ") || "ego-browser를 실행할 수 없다"}`);
  images.forEach((path, index) => {
    body = body.replaceAll(`(${path})`, `(${links[index]})`).replaceAll(`"${path}"`, `"${links[index]}"`);
    console.log(`UPLOADED ${path} ${links[index]}`);
  });
  writeFileSync(file, body);
}

const edited = spawnSync("gh", ["pr", "edit", pr, "-R", repo, "--body-file", file], { encoding: "utf8" });
if (edited.status !== 0) fail(edited.stderr?.trim() || "gh pr edit 실패");
console.log(`UPDATED ${edited.stdout.trim()}`);
