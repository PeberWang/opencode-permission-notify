// 六类三档单测：npm test
import assert from "node:assert/strict"
import { test } from "node:test"
import {
  classify,
  hostSummary,
  covers,
  head,
  hostMatch,
  parseClasses,
  promptBody,
  resolve,
  writeTargets,
  type Context,
  type Evaluation,
  type HostRule,
} from "../src/classes.ts"

const home = "/Users/u"
const project = "/Users/u/code/app"
const ctx = (call?: Context["call"]): Context => ({ project, home, call })
const ev = (action: string, resources: string[], effect: Evaluation["effect"] = "allow", metadata?: any): Evaluation => ({ action, resources, effect, metadata })
const cls = (e: Evaluation, c: Context) => classify(e, c).cls

test("项目外目录：读归类 2，写归类 1，凭证读归类 1，判不清归类 1", () => {
  assert.equal(cls(ev("external_directory", ["/etc/*"], "ask"), ctx({ tool: "read", input: { path: "/etc/hosts" } })), "2")
  assert.equal(cls(ev("external_directory", ["/Users/u/Desktop/x/*"], "ask"), ctx({ tool: "grep", input: { pattern: "a" } })), "2")
  assert.equal(cls(ev("external_directory", ["/Users/u/.ssh/*"], "ask"), ctx({ tool: "read", input: { path: "/Users/u/.ssh/config" } })), "1")
  assert.equal(cls(ev("external_directory", ["/Users/u/.openclaw/workspace/*"], "ask"), ctx({ tool: "read", input: { path: "/Users/u/.openclaw/workspace/secrets.json" } })), "1")
  assert.equal(cls(ev("external_directory", ["/Users/u/.config/opencode/*"]), ctx({ tool: "read", input: { path: "/Users/u/.config/opencode/AGENTS.md" } })), "6")
  const w = classify(ev("external_directory", ["/tmp/*"], "ask"), ctx({ tool: "write", input: { path: "/tmp/a.txt" } }))
  assert.equal(w.cls, "1")
  assert.deepEqual(w.what, ["write /tmp/a.txt"])
  assert.equal(cls(ev("external_directory", ["/opt/*"], "ask"), ctx({ tool: "shell", input: { command: "ls /opt" } })), "2")
  assert.equal(cls(ev("external_directory", ["/opt/*"], "ask"), ctx({ tool: "shell", input: { command: "rm -rf /opt/x" } })), "1")
  assert.equal(cls(ev("external_directory", ["/opt/*"], "ask"), ctx()), "1")
  assert.equal(cls(ev("external_directory", ["/opt/*"], "ask"), ctx({ tool: "webfetch" })), "1")
})

test("项目内：读归类 5，列目录归类 6，写入归类 4，删除与 .env 归类 1", () => {
  assert.equal(cls(ev("read", ["src/a.ts"]), ctx()), "5")
  assert.equal(cls(ev("grep", ["TODO"]), ctx()), "5")
  assert.equal(cls(ev("glob", ["**/*.ts"]), ctx()), "6")
  assert.equal(cls(ev("read", ["/etc/hosts"]), ctx()), "2")
  assert.equal(cls(ev("edit", ["src/a.ts"], "allow", { files: [{ file: "src/a.ts", status: "modified" }] }), ctx()), "4")
  assert.equal(cls(ev("edit", ["new.md"], "allow", { files: [{ file: "new.md", status: "added" }] }), ctx()), "4")
  assert.equal(cls(ev("edit", ["src/a.ts"], "allow", { files: [{ file: "src/a.ts", status: "deleted" }] }), ctx()), "1")
  assert.equal(cls(ev("edit", ["/tmp/a.txt"]), ctx()), "1")
  assert.equal(cls(ev("read", [".env"], "ask"), ctx()), "1")
  assert.equal(cls(ev("read", [".env.example"]), ctx()), "5")
})

test("shell：不可逆、提权、对外发布、写到项目外归类 1，其余归类 3", () => {
  const s = (cmd: string) => cls(ev("shell", [cmd]), ctx())
  assert.equal(s("pytest -q"), "3")
  assert.equal(s("git status --short"), "3")
  assert.equal(s("rm -rf build"), "1")
  assert.equal(s("FOO=1 sudo ls"), "1")
  assert.equal(s("git reset --hard HEAD~1"), "1")
  assert.equal(s("git push origin main"), "1")
  assert.equal(s("npm publish"), "1")
  assert.equal(s("curl -X POST https://x.io -d a=1"), "1")
  assert.equal(s("curl -s https://x.io"), "3")
  assert.equal(s("gh pr create --fill"), "1")
  assert.equal(s("echo hi > /tmp/out.txt"), "1")
  assert.equal(s("make 2>&1 | tee /tmp/build.log"), "1")
  assert.equal(s("echo hi > out.txt"), "3")
  assert.equal(s("cmd > /dev/null 2>&1"), "3")
  assert.equal(s("echo x > /Users/u/.config/opencode/memory/a.md"), "3")
  assert.equal(s(`python3 -c "open('/tmp/x','w').write('z')"`), "3") // 已知边界：解释器内部写文件看不见
  assert.equal(s("trash old.txt"), "3") // 可恢复的删除
})

test("查询类与 MCP：查询归类 6，发送、删除、写入外部系统归类 1", () => {
  assert.equal(cls(ev("webfetch", ["https://a.b"]), ctx()), "6")
  assert.equal(cls(ev("question", ["*"]), ctx()), "6")
  assert.equal(cls(ev("gmail_search_emails", ["*"]), ctx()), "6")
  assert.equal(cls(ev("notion_API-retrieve-a-page", ["*"]), ctx()), "6")
  assert.equal(cls(ev("gmail_send_email", ["*"]), ctx()), "1")
  assert.equal(cls(ev("github_create_pull_request", ["*"]), ctx()), "1")
  assert.equal(cls(ev("zotero_zotero_delete_item", ["*"]), ctx()), "1")
  assert.equal(cls(ev("zotero_zotero_add_item", ["*"]), ctx()), "1")
  assert.equal(cls(ev("deploy", ["prod"], "ask"), ctx()), "1")
})

const base: HostRule[] = [
  { action: "*", resource: "*", effect: "allow" },
  { action: "read", resource: "*.env", effect: "ask" },
]

test("宿主规则匹配：内置兜底不算，后匹配者优先，「 *」也匹配无参数命令", () => {
  assert.equal(hostMatch(base, "shell", ["ls"]), undefined)
  const rules: HostRule[] = [...base, { action: "shell", resource: "*", effect: "allow" }, { action: "shell", resource: "rm *", effect: "ask" }]
  assert.deepEqual(hostMatch(rules, "shell", ["ls -la"])?.effect, "allow")
  assert.deepEqual(hostMatch(rules, "shell", ["rm -rf x"])?.effect, "ask")
  assert.deepEqual(hostMatch(rules, "shell", ["rm"])?.effect, "ask")
  assert.deepEqual(hostMatch(rules, "shell", ["ls", "rm x"])?.effect, "ask")
  assert.equal(hostMatch(base, "read", ["a/.env"])?.effect, "ask")
  assert.deepEqual(hostMatch([...base, { action: "zotero_*", resource: "*", effect: "allow" }], "zotero_zotero_add_item", ["*"])?.effect, "allow")
})

test("你直接用编程代理：只照它自己的规则，这里的设置一概不参与", () => {
  const user = { "1": "pm", "2": "silent", "3": "human", "4": "pm" } as const
  for (const c of ["1", "2", "3", "4", "5", "6"] as const) {
    for (const handoff of [false, undefined]) {
      assert.equal(resolve({ cls: c, user, hostEffect: "allow", handoff }).tier, "silent", `${c} ${handoff}`)
      assert.equal(resolve({ cls: c, user, hostEffect: "ask", handoff }).tier, "human", `${c} ${handoff}`)
      assert.equal(resolve({ cls: c, user, hostEffect: "deny", handoff }).tier, "deny", `${c} ${handoff}`)
    }
  }
  // 编程代理放行类 1，你直接用时就放行：选了 PM 也不变
  const direct = resolve({ cls: "1", user: { "1": "pm" }, hostEffect: "allow", handoff: false })
  assert.deepEqual([direct.tier, direct.source, direct.pmDecides], ["silent", "host", undefined])
  assert.match(direct.why, /照它自己的规则/)
})

test("案头交办：没设的类同编程代理，设过的照设置；宿主 deny 放不开", () => {
  assert.equal(resolve({ cls: "3", user: {}, hostEffect: "allow", handoff: true }).tier, "silent")
  assert.equal(resolve({ cls: "3", user: {}, hostEffect: "ask", handoff: true }).tier, "human")
  assert.equal(resolve({ cls: "3", user: {}, hostEffect: "ask", handoff: true }).source, "host")
  assert.equal(resolve({ cls: "4", user: { "4": "silent" }, hostEffect: "ask", handoff: true }).tier, "silent")
  assert.equal(resolve({ cls: "2", user: { "2": "human" }, hostEffect: "allow", handoff: true }).tier, "human")
  assert.equal(resolve({ cls: "3", user: { "3": "silent" }, hostEffect: "deny", handoff: true }).tier, "deny")
})

test("交给 PM：类 2–4 放行后复核，类 1 先请 PM 判断，案头离线时问人", () => {
  const user = { "1": "pm", "2": "pm", "3": "pm", "4": "pm" } as const
  for (const c of ["2", "3", "4"] as const) {
    const r = resolve({ cls: c, user, hostEffect: "ask", pmOnline: true, handoff: true })
    assert.deepEqual([r.tier, r.pmDecides], ["pm", undefined], c)
  }
  const one = resolve({ cls: "1", user, hostEffect: "allow", pmOnline: true, handoff: true })
  assert.deepEqual([one.tier, one.pmDecides], ["pm", true])
  const offline = resolve({ cls: "1", user, hostEffect: "allow", pmOnline: false, handoff: true })
  assert.deepEqual([offline.tier, offline.fallback], ["human", "class1-pm-offline"])
  assert.equal(resolve({ cls: "3", user, hostEffect: "allow", pmOnline: false, handoff: true }).tier, "pm")
})

test("设置解析只收合法项；弹窗正文不超过四行", () => {
  assert.deepEqual(parseClasses({ "1": "human", "3": "silent", "7": "pm", "2": "maybe" }), { "1": "human", "3": "silent" })
  assert.deepEqual(parseClasses(undefined), {})
  assert.equal(promptBody(["a", "b"]), "a\nb")
  assert.equal(promptBody(["1", "2", "3", "4", "5", "6"]).split("\n").length, 4)
  assert.equal(promptBody(["1", "2", "3", "4"]).split("\n").length, 4)
  assert.equal(promptBody(["1", "2", "3", "4", "5", "6"]).split("\n")[3], "…另 3 项")
  assert.equal(promptBody(["1", "2", "3", "4", "5", "6"], "en").split("\n")[3], "…and 3 more")
})

test("命令解析与授权覆盖", () => {
  assert.equal(head("FOO=1 env nohup git push"), "git push")
  assert.deepEqual(writeTargets("echo a > /tmp/x && cat b | tee -a ~/y"), ["/tmp/x", "~/y"])
  assert.ok(covers({ kind: "write-external", pattern: "/tmp/*" }, { kind: "write-external", pattern: "/tmp/x/*" }))
  assert.ok(!covers({ kind: "write-external", pattern: "/tmp/x/*" }, { kind: "write-external", pattern: "/tmp/*" }))
  assert.ok(!covers({ kind: "shell", pattern: "git push origin main" }, { kind: "shell", pattern: "git push origin dev" }))
})

test("编程代理自己的规则按类归纳：给设置窗口看", () => {
  const rules: HostRule[] = [
    { action: "*", resource: "*", effect: "allow" },
    { action: "external_directory", resource: "*", effect: "ask" },
    { action: "shell", resource: "*", effect: "allow" },
    { action: "shell", resource: "git push *", effect: "ask" },
    { action: "edit", resource: "*", effect: "deny" },
  ]
  const s = hostSummary(rules)
  assert.equal(s["1"].effect, "mixed") // rm 放行、push 询问、项目外询问
  assert.equal(s["2"].effect, "mixed")
  assert.deepEqual([s["3"].effect, s["3"].rules], ["allow", ["shell * allow"]])
  assert.equal(s["4"].effect, "mixed") // edit 拒绝，write 没有规则：默认放行
  assert.deepEqual([s["5"].effect, s["5"].defaulted], ["allow", true])
})
