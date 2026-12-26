#!/usr/bin/env node
// PR 본문을 올린다. 본문이 가리키는 로컬 그림은 GitHub에 올려 그 주소로 바꾼다.
// 사용법: pr-body.mjs <owner/repo> <PR> <본문 파일>
//   그림은 본문에 로컬 절대 경로로 적는다: ![설명](/경로/그림.png) 또는 <img width="260" src="/경로/그림.png">
//   채우지 않은 자리(@@이름@@), 없는 그림, 다른 표기의 그림이 있으면 아무것도 올리지 않는다. 코드 블록과 `코드` 안은 보지 않는다.
//   본문 파일의 경로도 올린 주소로 바꿔 저장하므로, 다시 실행하면 새 그림만 올린다.
//   그림은 gh로 올릴 수 없어 ego-browser(GitHub에 로그인된 브라우저)로 PR의 새 댓글 칸에 올리고 칸은 비운다.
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
if (!existsSync(file)) fail(`본문 파일이 없다: ${file}`);

const CODE = /^[ \t>]*(?:(?:[-*+]|\d+\.)[ \t]+)*(?:(`{3,})[^`\n]*|(~{3,})[^\n]*)(?:\n[\s\S]*?^[ \t>]*(?:\1\2)[`~]*[ \t]*$|(?![^\n])[\s\S]*)|(?<!`)(`+)(?!`)[^\n]*?(?<!`)\3(?!`)/gm;
const IMAGE = /(!\[[^\]\n]*\]\()(https?:\/\/[^)\s]+|\/[^\n]+?\.(?:png|jpe?g|gif|webp))(\))|(<img\b[^>]*?\ssrc=")(https?:\/\/[^"]+|\/[^"\n]+)("[^>]*>)/gi;
function inProse(text, change) {
  let end = 0;
  let changed = "";
  for (const { 0: code, index } of text.matchAll(CODE)) {
    changed += change(text.slice(end, index)) + code;
    end = index + code.length;
  }
  return changed + change(text.slice(end));
}

const body = readFileSync(file, "utf8");
const blanks = new Set();
const images = new Set();
const unknown = [];
inProse(body, (prose) => {
  for (const [blank] of prose.matchAll(/@@(?!\s)[^@\n]+(?<!\s)@@/g)) blanks.add(blank);
  const rest = prose.replace(IMAGE, (_, open, link, close, tag, src) => {
    if ((link ?? src).startsWith("/")) images.add(link ?? src);
    return "";
  });
  unknown.push(...(rest.match(/(!\[|<img\b).*/gi) ?? []));
  return prose;
});
if (blanks.size) fail(`채우지 않은 자리: ${[...blanks].join(" ")}`);
if (unknown.length) fail(`읽을 수 없는 그림 표기(![설명](/절대/경로.png)나 <img src="/절대/경로.png">로 적는다): ${unknown.join(" ")}`);
const missing = [...images].filter((path) => !existsSync(path));
if (missing.length) fail(`없는 그림: ${missing.join(" ")}`);

const upload = (paths) => `
const space = await createTaskSpace("PR ${pr} 그림");
try {
  const page = space.page("p1");
  await page.goto("https://github.com/${repo}/pull/${pr}");
  await page.waitForTimeout(3500);
  const found = await page.evaluate(() => {
    const form = [...document.querySelectorAll("form")].filter((form) => form.querySelector("textarea[placeholder='Leave a comment']")).at(-1);
    const attach = [...(form?.querySelectorAll("button") ?? [])].find((button) => /Paste, drop, or click to add files/.test(button.ariaLabel || button.textContent));
    if (!attach) return false;
    form.querySelector("textarea").dataset.prBody = "box";
    attach.dataset.prBody = "attach";
    return true;
  });
  if (!found) throw new Error("새 댓글 칸을 찾지 못했다(GitHub에 로그인되어 있는지 본다)");
  const written = () => page.evaluate(() => document.querySelector("[data-pr-body=box]").value);
  if (await written()) throw new Error("새 댓글 칸에 쓰던 글이 있다");
  const links = [];
  for (const path of ${JSON.stringify(paths)}) {
    const chooser = page.waitForFileChooser({ timeout: 10000 });
    await page.click("loc=css:[data-pr-body=attach]");
    await (await chooser).setFiles(path);
    let link;
    for (let tries = 0; tries < 60 && !link; tries++) {
      await page.waitForTimeout(500);
      link = (await written()).match(/https:\\/\\/github\\.com\\/user-attachments\\/assets\\/[\\w-]+/)?.[0];
    }
    await page.fill("loc=css:[data-pr-body=box]", "");
    await page.waitForTimeout(500);
    if (!link || links.includes(link)) throw new Error(path + " 올리기 실패");
    links.push(link);
  }
  console.log("LINKS " + JSON.stringify(links));
} catch (error) {
  console.log("REASON " + error.message.split("\\n")[0]);
} finally {
  await space.finish({ keep: [] });
}
`;

if (images.size) {
  const paths = [...images];
  const { stdout, stderr } = spawnSync("ego-browser", ["nodejs"], { input: upload(paths), encoding: "utf8" });
  const output = `${stdout ?? ""}\n${stderr ?? ""}`;
  const links = JSON.parse(output.match(/^LINKS (.*)$/m)?.[1] ?? "[]");
  if (links.length !== paths.length) fail(`그림을 올리지 못했다: ${output.match(/^REASON (.*)$/m)?.[1] ?? (output.trim() || "ego-browser를 실행할 수 없다")}`);
  const linkOf = new Map(paths.map((path, index) => [path, links[index]]));
  const swap = (path) => linkOf.get(path) ?? path;
  writeFileSync(file, inProse(body, (prose) => prose.replace(IMAGE, (_, open, link, close, tag, src, end) => (tag ? tag + swap(src) + end : open + swap(link) + close))));
  linkOf.forEach((link, path) => console.log(`UPLOADED ${path} ${link}`));
}

const edited = spawnSync("gh", ["pr", "edit", pr, "-R", repo, "--body-file", file], { encoding: "utf8" });
if (edited.status !== 0) fail(edited.stderr?.trim() || "gh pr edit 실패");
console.log(`UPDATED ${edited.stdout.trim()}`);
