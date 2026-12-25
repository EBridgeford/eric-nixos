// opencode server plugin: agent worktrees made and removed with git-twig, with Forge's build output seeded in.
//
// create  `git twig new --detach <dir> <commit>`: an ordinary linked worktree whose files are copy-on-write clones
//         of a donor checkout, each verified against the commit (twig hands the request to `git worktree add` where
//         it cannot share). If twig fails, a partial registration is force-removed and Git checks the files out.
//         Then, for a Rust workspace whose target/ is ignored: target/ becomes a btrfs subvolume of its own (kept out
//         of the /home snapshots, removed with the worktree), and `forge worktree seed <source>` clones the source
//         checkout's built dependencies into it. Neither step fails the creation.
// remove  `git twig remove [--force] <dir>` (Git's removal: refuses tracked changes and untracked files unless
//         forced), then `git worktree prune`. target/ is ignored, so it goes with the worktree. Branches are kept.
// list    `git worktree list --porcelain`: the first entry is the root, missing directories are dropped.
//
// Options (set by modules/worktrees.nix): { twig: string, forge?: string, btrfs?: string }, executables.
// No dependencies: Plugin.define is the identity, so the default export is the plain plugin object.
import { spawn } from "node:child_process"
import { existsSync, mkdirSync, realpathSync, statSync } from "node:fs"
import { dirname, join, resolve } from "node:path"

export interface Options {
  readonly twig: string
  readonly forge?: string
  readonly btrfs?: string
}
interface Context {
  readonly signal: AbortSignal
}
interface Result {
  readonly code: number | null
  readonly stdout: string
  readonly stderr: string
}

const log = (message: string) => console.warn("twig-worktrees: " + message)
const text = (error: unknown) => (error instanceof Error ? error.message : String(error))

function run(command: string, args: readonly string[], cwd: string, signal: AbortSignal, env: Record<string, string> = {}): Promise<Result> {
  return new Promise((done, fail) => {
    if (signal.aborted) return fail(signal.reason ?? new Error("aborted"))
    const child = spawn(command, [...args], { cwd, env: { ...process.env, ...env }, stdio: ["ignore", "pipe", "pipe"] })
    let stdout = ""
    let stderr = ""
    child.stdout.setEncoding("utf8").on("data", (c: string) => (stdout += c))
    child.stderr.setEncoding("utf8").on("data", (c: string) => (stderr += c))
    const abort = () => child.kill("SIGTERM")
    signal.addEventListener("abort", abort, { once: true })
    child.once("error", (e) => {
      signal.removeEventListener("abort", abort)
      fail(e)
    })
    child.once("close", (code) => {
      signal.removeEventListener("abort", abort)
      if (signal.aborted) return fail(signal.reason ?? new Error("aborted"))
      done({ code, stdout, stderr })
    })
  })
}

const failure = (r: Result, what: string) => new Error(r.stderr.trim() || r.stdout.trim() || what + " failed (exit " + r.code + ")")

async function git(cwd: string, args: readonly string[], signal: AbortSignal): Promise<string> {
  const r = await run("git", args, cwd, signal)
  if (r.code !== 0) throw failure(r, "git " + args[0])
  return r.stdout
}

const isDir = (p: string) => {
  try {
    return statSync(p).isDirectory()
  } catch {
    return false
  }
}

async function registered(top: string, dir: string, signal: AbortSignal): Promise<boolean> {
  const out = await git(top, ["worktree", "list", "--porcelain"], signal).catch(() => "")
  return out.split("\n").some((line) => line === "worktree " + dir)
}

async function create(options: Options, input: { sourceDirectory: string; directory: string; branch?: string }, ctx: Context) {
  const source = resolve(input.sourceDirectory)
  const dir = resolve(source, input.directory)
  const ref = input.branch && input.branch !== "" ? input.branch : "HEAD"
  if (ref.startsWith("-")) throw new Error("invalid start point: " + ref)
  const top = (await git(source, ["rev-parse", "--show-toplevel"], ctx.signal)).trim()
  const commit = (await git(top, ["rev-parse", "--verify", "--end-of-options", ref + "^{commit}"], ctx.signal)).trim()
  mkdirSync(dirname(dir), { recursive: true })

  const twig = await run(options.twig, ["new", "--detach", dir, commit], top, ctx.signal, { TWIG_TRACE: "1" }).catch(
    (error): Result => {
      if (ctx.signal.aborted) throw error
      return { code: null, stdout: "", stderr: text(error) }
    },
  )
  if (twig.code !== 0) {
    log("git twig new failed, checking out with git: " + (twig.stderr.trim().split("\n").slice(-3).join("; ") || "exit " + twig.code))
    if (await registered(top, dir, ctx.signal)) await git(top, ["worktree", "remove", "--force", dir], ctx.signal)
    await git(top, ["worktree", "add", "--detach", "--", dir, commit], ctx.signal)
  } else {
    const backend = twig.stderr.split("\n").filter((l) => /backend|delegat|native|clone/i.test(l)).slice(0, 2).join("; ")
    if (backend) log(dir + ": " + backend)
  }
  if (!isDir(dir)) throw new Error("the worktree was not created at " + dir)
  await prepareTarget(options, top, dir, ctx.signal)
  return { directory: realpathSync(dir) }
}

// target/ as a subvolume, then the seed. Only for Rust workspaces that ignore target/, so the worktree stays clean.
async function prepareTarget(options: Options, top: string, dir: string, signal: AbortSignal) {
  if (!existsSync(join(dir, "Cargo.toml"))) return
  const target = join(dir, "target")
  const ignored = (await run("git", ["check-ignore", "-q", "target/"], dir, signal)).code === 0
  if (!ignored) return
  if (options.btrfs && !existsSync(target)) {
    const r = await run(options.btrfs, ["-q", "subvolume", "create", target], dir, signal).catch((e): Result => ({ code: null, stdout: "", stderr: text(e) }))
    if (r.code !== 0) log("target/ of " + dir + " stays a plain directory: " + (r.stderr.trim() || "exit " + r.code))
  }
  if (!options.forge || !isDir(join(top, "target"))) return
  const r = await run(options.forge, ["worktree", "seed", top], dir, signal).catch((e): Result => {
    if (signal.aborted) throw e
    return { code: null, stdout: "", stderr: text(e) }
  })
  if (r.code !== 0) log("forge worktree seed in " + dir + ": " + (r.stderr.trim() || "exit " + r.code))
}

async function remove(options: Options, input: { directory: string; force: boolean }, ctx: Context) {
  const dir = resolve(input.directory)
  if (!existsSync(dir)) {
    if (input.force) return
    throw new Error("Cannot check " + dir + " for changes because it is missing; remove it with force")
  }
  const common = (await git(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"], ctx.signal)).trim()
  const r = await run(options.twig, ["remove", ...(input.force ? ["--force"] : []), dir], common, ctx.signal)
  if (r.code !== 0) {
    const message = (r.stderr.trim() || "git twig remove failed (exit " + r.code + ")").replace(/^fatal: /, "")
    throw new Error(/modified or untracked files|is dirty|is locked/i.test(message) ? message + " (remove it with force)" : message)
  }
  await git(common, ["worktree", "prune"], ctx.signal).catch(() => "")
}

async function list(sourceDirectory: string, ctx: Context) {
  const out = await git(resolve(sourceDirectory), ["worktree", "list", "--porcelain"], ctx.signal)
  const entries: { directory: string; type: "root" | "worktree" }[] = []
  for (const block of out.split("\n\n")) {
    const line = block.split("\n").find((l) => l.startsWith("worktree "))
    if (!line) continue
    const directory = line.slice("worktree ".length)
    const type = entries.length === 0 ? "root" : "worktree"
    if (type === "worktree" && !isDir(directory)) continue
    entries.push({ directory: isDir(directory) ? realpathSync(directory) : directory, type })
  }
  return entries
}

export function makeStrategy(raw: unknown) {
  const o = (typeof raw === "object" && raw !== null ? raw : {}) as Record<string, unknown>
  for (const key of Object.keys(o)) if (!["twig", "forge", "btrfs"].includes(key)) throw new Error("twig-worktrees: unknown option " + key)
  for (const key of ["twig", "forge", "btrfs"]) {
    if (o[key] !== undefined && (typeof o[key] !== "string" || o[key] === "")) throw new Error("twig-worktrees: " + key + " must be a path")
  }
  if (!o.twig) throw new Error("twig-worktrees: the twig option is required")
  const options = o as unknown as Options
  return {
    id: "twig",
    create: (input: { sourceDirectory: string; directory: string; branch?: string }, ctx: Context) => create(options, input, ctx),
    remove: (input: { directory: string; force: boolean }, ctx: Context) => remove(options, input, ctx),
    list: (sourceDirectory: string, ctx: Context) => list(sourceDirectory, ctx),
  }
}

export default {
  id: "twig.worktrees",
  async setup(ctx: { options: unknown; worktree: { transform: (f: (editor: { add(d: unknown): void }) => void) => Promise<unknown> } }) {
    const strategy = makeStrategy(ctx.options)
    await ctx.worktree.transform((editor) => editor.add(strategy))
  },
}