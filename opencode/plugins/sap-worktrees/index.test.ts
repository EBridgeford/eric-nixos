// Runs the strategy against throwaway repositories under $SAP_WORKTREES_TEST_DIR (default /tmp/opencode), with the
// real git-sap when SAP names it. `effect` must resolve, as it does inside opencode: from a copy of this directory with
// node_modules/effect linked to opencode's (effect 4.1.0), `bun test` there.
import { afterAll, beforeAll, expect, test } from "bun:test"
import { execFileSync } from "node:child_process"
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { Effect, Logger } from "effect"
import plugin, { makeStrategy } from "./index.ts"

const sap = process.env.SAP ?? ""
const base = process.env.SAP_WORKTREES_TEST_DIR ?? "/tmp/opencode"
const ctx = { signal: new AbortController().signal }
const env = { ...process.env, GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@example.invalid", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@example.invalid" }
const sh = (cwd: string, ...args: string[]) => execFileSync(args[0], args.slice(1), { cwd, env, encoding: "utf8" })
let root: string, repo: string, forge: string

beforeAll(() => {
  root = mkdtempSync(join(base, "sap-worktrees-test-"))
  repo = join(root, "repo")
  sh(root, "git", "init", "-q", "-b", "main", repo)
  writeFileSync(join(repo, "Cargo.toml"), "[package]\nname = \"x\"\n")
  writeFileSync(join(repo, ".gitignore"), "target/\n")
  writeFileSync(join(repo, "big.txt"), "x".repeat(200_000))
  sh(repo, "git", "add", "-A")
  sh(repo, "git", "commit", "-q", "-m", "init")
  sh(repo, "mkdir", "target")
  forge = join(root, "forge")
  writeFileSync(forge, `#!/bin/sh\necho "$@ $PWD" >> ${root}/forge.log\n`)
  chmodSync(forge, 0o755)
})
afterAll(() => rmSync(root, { recursive: true, force: true }))

test("options are checked", () => {
  expect(() => makeStrategy({})).toThrow(/sap option is required/)
  expect(() => makeStrategy({ sap: "x", twig: "y" })).toThrow(/unknown option twig/)
  expect(() => makeStrategy({ sap: "" })).toThrow(/must be a path/)
})

test("the Effect plugin registers the strategy and logs through opencode's logger", async () => {
  const added: any[] = []
  const lines: string[] = []
  const text = (m: unknown) => (Array.isArray(m) ? m.map(String).join(" ") : String(m))
  const capture = Logger.layer([Logger.make(({ logLevel, message }) => void lines.push(logLevel + " " + text(message)))])
  const missing = join(root, "no-such-sap")
  const transform = (f: (editor: any) => void) => Effect.sync(() => f({ add: (d: any) => added.push(d) }))
  await Effect.runPromise(plugin.effect({ options: { sap: missing }, worktree: { transform } }))
  expect(added.map((d) => d.id)).toEqual(["sap"])
  const dir = join(root, "wt", "logged")
  const made: any = await Effect.runPromise(added[0].create({ sourceDirectory: repo, directory: dir }).pipe(Effect.provide(capture)))
  expect(made.directory).toBe(dir)
  expect(lines).toEqual([`Warn sap-worktrees: ${missing} is not executable, checking out with git`])
  await Effect.runPromise(added[0].remove({ directory: dir, force: false }))
  expect(existsSync(dir)).toBe(false)
})

test.skipIf(!sap || !existsSync(sap))("create clones with git-sap, seeds, refuses a dirty remove and removes a clean one", async () => {
  const s = makeStrategy({ sap, forge })
  const dir = join(root, "wt", "a")
  const head = sh(repo, "git", "rev-parse", "HEAD").trim()
  const made = await s.create({ sourceDirectory: repo, directory: dir }, ctx)
  expect(made.directory).toBe(dir)
  expect(sh(dir, "git", "rev-parse", "HEAD").trim()).toBe(head)
  expect(sh(dir, "git", "status", "--porcelain")).toBe("")
  expect(sh(dir, "git", "rev-parse", "--abbrev-ref", "HEAD").trim()).toBe("HEAD") // detached
  expect(readFileSync(join(root, "forge.log"), "utf8")).toContain(`worktree seed ${repo} ${dir}`)
  expect((await s.list(repo, ctx)).map((e) => e.type)).toEqual(["root", "worktree"])
  writeFileSync(join(dir, "new.txt"), "x")
  await expect(s.remove({ directory: dir, force: false }, ctx)).rejects.toThrow(/remove it with force/)
  expect(existsSync(dir)).toBe(true)
  rmSync(join(dir, "new.txt"))
  await s.remove({ directory: dir, force: false }, ctx)
  expect(existsSync(dir)).toBe(false)
  expect(sh(repo, "git", "worktree", "list", "--porcelain")).not.toContain(dir)
})

test("a missing git-sap checks out with git", async () => {
  const s = makeStrategy({ sap: join(root, "no-such-sap") })
  const dir = join(root, "wt", "b")
  await s.create({ sourceDirectory: repo, directory: dir, branch: "main" }, ctx)
  expect(sh(dir, "git", "status", "--porcelain")).toBe("")
  await s.remove({ directory: dir, force: true }, ctx)
  expect(existsSync(dir)).toBe(false)
})

test("a failing git-sap leaves no registration and git checks out", async () => {
  const bad = join(root, "bad-sap")
  writeFileSync(bad, "#!/bin/sh\ngit worktree add -q --detach \"$3\" \"$4\" && echo boom >&2 && exit 1\n")
  chmodSync(bad, 0o755)
  const s = makeStrategy({ sap: bad })
  const dir = join(root, "wt", "c")
  await s.create({ sourceDirectory: repo, directory: dir }, ctx)
  expect(sh(dir, "git", "status", "--porcelain")).toBe("")
  await s.remove({ directory: dir, force: false }, ctx)
})

test("a missing worktree needs force", async () => {
  const s = makeStrategy({ sap })
  await expect(s.remove({ directory: join(root, "gone"), force: false }, ctx)).rejects.toThrow(/with force/)
  await s.remove({ directory: join(root, "gone"), force: true }, ctx)
})