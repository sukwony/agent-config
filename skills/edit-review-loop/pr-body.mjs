#!/usr/bin/env node
// PR 본문을 올린다. 본문이 가리키는 로컬 그림은 GitHub에 올려 그 주소로 바꾼다.
// 사용법: pr-body.mjs <owner/repo> <PR> <본문 파일>
//   그림은 본문에 로컬 절대 경로로 적는다: ![설명](/경로/그림.png) 또는 <img width="260" src="/경로/그림.png">
//   채우지 않은 자리(@@이름@@), 없는 그림, 그림으로 읽히지 않는 표기가 있으면 아무것도 올리지 않는다.
//   마크다운을 직접 읽지 않고 GitHub가 변환한 결과에서 찾는다. 코드 안은 보지 않는다.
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

const body = readFileSync(file, "utf8");
const rendered = spawnSync("gh", ["api", "markdown", "--input", "-"], { input: JSON.stringify({ text: body, mode: "gfm", context: repo }), encoding: "utf8" });
if (rendered.status !== 0) fail(`본문을 변환하지 못했다: ${rendered.stderr?.trim() || "gh를 실행할 수 없다"}`);

const plain = (html) => html.replace(/&(lt|gt|quot|#39|amp);/g, (_, name) => ({ lt: "<", gt: ">", quot: '"', "#39": "'", amp: "&" })[name]);
const shown = rendered.stdout.replace(/<(pre|code)\b[\s\S]*?<\/\1>/g, "");
const text = plain(shown.replace(/<[^>]*>/g, ""));
const decoded = (link) => {
  try {
    return decodeURI(link);
  } catch {
    return link;
  }
};
const images = new Set([...shown.matchAll(/<img\b[^>]*?\ssrc="([^"]*)"/g)].map(([, link]) => decoded(plain(link))).filter((link) => !/^https?:/.test(link)));

const attributes = [...shown.matchAll(/\s(?:href|src|alt)="([^"]*)"/g)].map(([, value]) => decoded(plain(value)));
const blanks = [text, ...attributes].join("\n").match(/@@(?!\s).*?\S@@/g);
if (blanks) fail(`채우지 않은 자리: ${[...new Set(blanks)].join(" ")}`);
const broken = text.match(/!\[.*/g);
if (broken) fail(`그림으로 읽히지 않는 표기(경로에 공백이나 괄호가 있으면 ![설명](</경로/그림.png>)로 적는다): ${broken.join(" ")}`);
if (/<img\b(?![^>]*\ssrc=")/.test(shown)) fail("주소가 사라진 그림이 있다(file://가 아니라 절대 경로로 적는다)");
const missing = [...images].filter((path) => !path.startsWith("/") || !existsSync(path));
if (missing.length) fail(`없는 그림(절대 경로로 적는다): ${missing.join(" ")}`);
const unwritten = [...images].filter((path) => !body.includes(path));
if (unwritten.length) fail(`본문에서 찾을 수 없는 경로(파일 이름 그대로 적는다): ${unwritten.join(" ")}`);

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

const paths = [...images];
if (paths.length) {
  const { stdout, stderr } = spawnSync("ego-browser", ["nodejs"], { input: upload(paths), encoding: "utf8" });
  const output = `${stdout ?? ""}\n${stderr ?? ""}`;
  const links = JSON.parse(output.match(/^LINKS (.*)$/m)?.[1] ?? "[]");
  if (links.length !== paths.length) fail(`그림을 올리지 못했다: ${output.match(/^REASON (.*)$/m)?.[1] ?? (output.trim() || "ego-browser를 실행할 수 없다")}`);
  let linked = body;
  const byLength = paths.map((path, index) => [path, links[index]]).sort(([a], [b]) => b.length - a.length);
  for (const [path, link] of byLength) linked = linked.replaceAll(`<${path}>`, link).replaceAll(path, link);
  writeFileSync(file, linked);
  paths.forEach((path, index) => console.log(`UPLOADED ${path} ${links[index]}`));
}

const edited = spawnSync("gh", ["pr", "edit", pr, "-R", repo, "--body-file", file], { encoding: "utf8" });
if (edited.status !== 0) fail(edited.stderr?.trim() || "gh pr edit 실패");
console.log(`UPDATED ${edited.stdout.trim()}`);
