// opencode server plugin: copy-on-write worktrees for btrfs (and other reflink filesystems), seeded by Forge.
//
// create  `git worktree add --detach --no-checkout`, then, when the start point is the source checkout's HEAD and
//         its files add up to cloneMinBytes or more, reflink-copies its clean tracked files (`cp --reflink=always`), writes the rest from Git and refreshes
//         the index. Any other start point, or a copy that fails, gets an ordinary Git checkout. A worktree is
//         never left differing from its commit: `git status` must be clean, or the files are written again by
//         `git reset --hard`. Then, for a Rust workspace whose source checkout has a target/, `forge worktree seed`
//         clones the built dependencies into the new target/ (failure is logged, not fatal).
// remove  `git worktree remove [--force]` from the common Git directory. Branches are kept; the worktree's
//         target/ is ignored, so it goes with the worktree.
// list    `git worktree list --porcelain`: the first entry is the root, missing directories are dropped.
//
// Options: { forge?: string, cloneMinBytes?: number } — the forge executable (set by modules/forge.nix) and the
// tree size from which files are cloned instead of checked out (default 256 MiB). No dependencies: Plugin.define is
// the identity, so the default export is the plain plugin object.
import { spawn } from "node:child_process"
import { existsSync, realpathSync, statSync } from "node:fs"
import { join, resolve } from "node:path"

export interface Options {
  readonly forge?: string
  /** Clone only when HEAD's files add up to this many bytes (default 256 MiB); smaller trees are checked out. */
  readonly cloneMinBytes?: number
}

const DEFAULT_CLONE_MIN_BYTES = 256 * 1024 * 1024
interface Context {
  readonly signal: AbortSignal
}
interface Result {
  readonly code: number | null
  readonly stdout: string
  readonly stderr: string
}

const log = (message: string) => console.warn("cow-worktrees: " + message)

function run(
  command: string,
  args: readonly string[],
  cwd: string,
  signal: AbortSignal,
  options: { input?: string; env?: Record<string, string> } = {},
): Promise<Result> {
  return new Promise((done, fail) => {
    if (signal.aborted) return fail(signal.reason ?? new Error("aborted"))
    const child = spawn(command, [...args], {
      cwd,
      env: { ...process.env, ...options.env },
      stdio: [options.input === undefined ? "ignore" : "pipe", "pipe", "pipe"],
    })
    let stdout = ""
    let stderr = ""
    child.stdout!.setEncoding("utf8").on("data", (c: string) => (stdout += c))
    child.stderr!.setEncoding("utf8").on("data", (c: string) => (stderr += c))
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
    if (options.input !== undefined) child.stdin!.end(options.input)
  })
}

async function git(cwd: string, args: readonly string[], signal: AbortSignal, input?: string): Promise<string> {
  const r = await run("git", args, cwd, signal, { input })
  if (r.code !== 0) throw new Error((r.stderr.trim() || r.stdout.trim() || "git " + args[0] + " failed") + "")
  return r.stdout
}

const isDir = (p: string) => {
  try {
    return statSync(p).isDirectory()
  } catch {
    return false
  }
}

// Paths with staged or unstaged changes in `top` (both names of a rename), read without taking the index lock.
async function changedPaths(top: string, signal: AbortSignal): Promise<Set<string>> {
  const r = await run("git", ["status", "--porcelain=v1", "-z", "--untracked-files=no", "--ignore-submodules=all"], top, signal, {
    env: { GIT_OPTIONAL_LOCKS: "0" },
  })
  if (r.code !== 0) throw new Error(r.stderr.trim() || "git status failed")
  const out = new Set<string>()
  const parts = r.stdout.split("\0")
  for (let i = 0; i < parts.length; i++) {
    const entry = parts[i]
    if (entry.length < 4) continue
    out.add(entry.slice(3))
    if (entry[0] === "R" || entry[0] === "C") out.add(parts[++i])
  }
  return out
}

// The size of a commit's files. Cloned files start cold in the page cache, so the index refresh reads each one
// from disk once: on a-rust-project (56 MB) that took 2.8 s against 0.15 s for a checkout, and saved only 56 MB.
async function treeBytes(top: string, commit: string, signal: AbortSignal): Promise<number> {
  let total = 0
  for (const line of (await git(top, ["ls-tree", "-r", "-l", "--full-tree", "-z", commit], signal)).split("\0")) {
    const size = Number(line.slice(0, line.indexOf("\t")).split(/ +/)[3])
    if (Number.isFinite(size)) total += size
  }
  return total
}

// Fills the new worktree `dir` (created with --no-checkout at `top`'s HEAD) from `top`'s files. Returns how many
// files were cloned; throws when the clone could not be made, and the caller writes the files from Git instead.
async function cloneFiles(top: string, dir: string, signal: AbortSignal): Promise<number> {
  const changed = await changedPaths(top, signal)
  const tree = (await git(top, ["ls-tree", "-r", "-l", "--full-tree", "-z", "HEAD"], signal)).split("\0")
  const files: string[] = []
  const rest: string[] = []
  for (const line of tree) {
    const tab = line.indexOf("\t")
    if (tab < 0) continue
    const [mode, type] = line.slice(0, tab).split(/ +/)
    const path = line.slice(tab + 1)
    if (type !== "blob") continue // submodules stay empty, as with git worktree add
    if ((mode === "100644" || mode === "100755" || mode === "120000") && !changed.has(path)) files.push(path)
    else rest.push(path)
  }
  if (files.length > 0) {
    const cp = await run("xargs", ["-0", "cp", "-a", "--reflink=always", "--parents", "-t", dir, "--"], top, signal, {
      input: files.join("\0") + "\0",
    })
    if (cp.code !== 0) throw new Error(cp.stderr.trim().split("\n").slice(0, 3).join("; ") || "cp failed")
  }
  // A mixed reset fills the index from HEAD and refreshes it against the clones, in parallel (a plain
  // `update-index --refresh` rehashes every file in one thread: 30x slower on a-rust-project).
  await git(dir, ["reset", "--quiet"], signal)
  // Writes what was not cloned: files changed in the source checkout.
  if (rest.length > 0) await git(dir, ["checkout-index", "--force", "--stdin", "-z"], signal, rest.join("\0") + "\0")
  return files.length
}

async function create(options: Options, input: { sourceDirectory: string; directory: string; branch?: string }, ctx: Context) {
  const source = resolve(input.sourceDirectory)
  const dir = resolve(source, input.directory)
  const ref = input.branch && input.branch !== "" ? input.branch : "HEAD"
  if (ref.startsWith("-")) throw new Error("invalid start point: " + ref)
  const top = (await git(source, ["rev-parse", "--show-toplevel"], ctx.signal)).trim()
  const commit = (await git(top, ["rev-parse", "--verify", "--end-of-options", ref + "^{commit}"], ctx.signal)).trim()
  const head = (await git(top, ["rev-parse", "--verify", "HEAD"], ctx.signal).catch(() => "")).trim()

  if (commit !== head || (await treeBytes(top, commit, ctx.signal)) < (options.cloneMinBytes ?? DEFAULT_CLONE_MIN_BYTES)) {
    await git(top, ["worktree", "add", "--detach", "--", dir, commit], ctx.signal)
  } else {
    await git(top, ["worktree", "add", "--detach", "--no-checkout", "--", dir, commit], ctx.signal)
    try {
      await cloneFiles(top, dir, ctx.signal)
    } catch (error) {
      if (ctx.signal.aborted) throw error
      log("clone from " + top + " failed, writing the files with git: " + (error instanceof Error ? error.message : String(error)))
      await git(dir, ["reset", "--hard", "--quiet", commit], ctx.signal)
    }
    const status = await git(dir, ["status", "--porcelain", "--untracked-files=no"], ctx.signal)
    if (status.trim() !== "") {
      log(dir + " differed from " + commit + " after the clone; writing the files with git")
      await git(dir, ["reset", "--hard", "--quiet", commit], ctx.signal)
    }
  }
  if (!isDir(dir)) throw new Error("the worktree was not created at " + dir)
  await seed(options, top, dir, ctx.signal)
  return { directory: realpathSync(dir) }
}

async function seed(options: Options, top: string, dir: string, signal: AbortSignal) {
  if (!options.forge || !existsSync(join(dir, "Cargo.toml")) || !isDir(join(top, "target"))) return
  try {
    const r = await run(options.forge, ["worktree", "seed", top], dir, signal)
    if (r.code !== 0) log("forge worktree seed in " + dir + ": " + (r.stderr.trim() || "exit " + r.code))
  } catch (error) {
    if (signal.aborted) throw error
    log("forge worktree seed did not start: " + (error instanceof Error ? error.message : String(error)))
  }
}

async function remove(input: { directory: string; force: boolean }, ctx: Context) {
  const dir = resolve(input.directory)
  if (!existsSync(dir)) {
    if (input.force) return
    throw new Error("Cannot check " + dir + " for changes because it is missing; remove it with force")
  }
  const common = (await git(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"], ctx.signal)).trim()
  try {
    await git(common, ["worktree", "remove", ...(input.force ? ["--force"] : []), dir], ctx.signal)
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error)
    if (/contains modified or untracked files|is dirty/i.test(message)) throw new Error(message + " (remove it with force)")
    throw error
  }
}

async function list(sourceDirectory: string, ctx: Context) {
  const out = await git(resolve(sourceDirectory), ["worktree", "list", "--porcelain"], ctx.signal)
  const entries: { directory: string; type: "root" | "worktree" }[] = []
  for (const block of out.split("\n\n")) {
    const line = block.split("\n").find((l) => l.startsWith("worktree "))
    if (!line) continue
    const directory = line.slice("worktree ".length)
    const type = entries.length === 0 ? "root" : "worktree"
    if (!isDir(directory)) {
      if (type === "root") entries.push({ directory, type })
      continue
    }
    entries.push({ directory: realpathSync(directory), type })
  }
  return entries.filter((e) => e.type === "worktree" || isDir(e.directory))
}

export function makeStrategy(raw: unknown) {
  const options: Options = typeof raw === "object" && raw !== null ? (raw as Options) : {}
  if (options.forge !== undefined && typeof options.forge !== "string") throw new Error("cow-worktrees: forge must be a path")
  if (options.cloneMinBytes !== undefined && !(Number.isFinite(options.cloneMinBytes) && options.cloneMinBytes >= 0))
    throw new Error("cow-worktrees: cloneMinBytes must be a non-negative number")
  return {
    id: "cow",
    create: (input: { sourceDirectory: string; directory: string; branch?: string }, ctx: Context) => create(options, input, ctx),
    remove: (input: { directory: string; force: boolean }, ctx: Context) => remove(input, ctx),
    list: (sourceDirectory: string, ctx: Context) => list(sourceDirectory, ctx),
  }
}

export default {
  id: "cow.worktrees",
  async setup(ctx: { options: unknown; worktree: { transform: (f: (editor: { add(d: unknown): void }) => void) => Promise<unknown> } }) {
    const strategy = makeStrategy(ctx.options)
    await ctx.worktree.transform((editor) => editor.add(strategy))
  },
}