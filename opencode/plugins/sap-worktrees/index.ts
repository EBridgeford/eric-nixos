// opencode server plugin: agent worktrees made with git-sap (github:EBridgeford/sap, a Linux port of rtzll/sap), with
// Forge's build output
// seeded in.
//
// create  `git-sap new --detach <dir> <commit>`: an ordinary linked worktree whose tracked files are reflink clones
//         of the source checkout's, each verified against its blob (sap hands anything it cannot share to
//         `git worktree add`). Reflinks cross btrfs subvolumes, so the source can sit in ~ and the worktree in
//         ~/.nosnap. If git-sap is missing or fails, a partial registration is force-removed and Git checks the
//         files out. Then, for a Rust workspace whose source checkout has a target/, `forge worktree seed <source>`
//         clones its built dependencies in. The seed never fails the creation.
// remove  `git worktree remove [--force] <dir>` from the common Git dir (refuses tracked changes and untracked
//         files unless forced; target/ is ignored, so it goes with the worktree), then `git worktree prune`.
//         Branches are kept.
// list    `git worktree list --porcelain`: the first entry is the root, missing directories are dropped.
//
// Options (set by modules/worktrees.nix): { sap: string, forge?: string }, executables. A sap path that is not
// executable means Git checks the files out.
// The default export is an Effect plugin (Plugin.define is the identity, so it is the plain object), for opencode's
// logger; makeStrategy is the same strategy with Promises, for tests.
import { spawn } from "node:child_process"
import { Effect } from "effect"
import { accessSync, constants, existsSync, mkdirSync, realpathSync, statSync } from "node:fs"
import { dirname, join, resolve } from "node:path"

export interface Options {
  readonly sap: string
  readonly forge?: string
}
interface Context {
  readonly signal: AbortSignal
  readonly log?: (level: "info" | "warn", message: string) => void
}
type CreateInput = { sourceDirectory: string; directory: string; branch?: string }
type RemoveInput = { directory: string; force: boolean }
interface Result {
  readonly code: number | null
  readonly stdout: string
  readonly stderr: string
}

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

// A failed start (missing executable) as a result, so callers fall back; an abort still throws.
const attempt = (signal: AbortSignal, p: Promise<Result>) =>
  p.catch((error): Result => {
    if (signal.aborted) throw error
    return { code: null, stdout: "", stderr: text(error) }
  })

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

const executable = (p: string) => {
  try {
    accessSync(p, constants.X_OK)
    return statSync(p).isFile()
  } catch {
    return false
  }
}

async function registered(top: string, dir: string, signal: AbortSignal): Promise<boolean> {
  const out = await git(top, ["worktree", "list", "--porcelain"], signal).catch(() => "")
  return out.split("\n").some((line) => line === "worktree " + dir)
}

const say = (ctx: Context, level: "info" | "warn", message: string) =>
  ctx.log ? ctx.log(level, message) : console.warn("sap-worktrees: " + message)

async function create(options: Options, input: CreateInput, ctx: Context) {
  const source = resolve(input.sourceDirectory)
  const dir = resolve(source, input.directory)
  const ref = input.branch && input.branch !== "" ? input.branch : "HEAD"
  if (ref.startsWith("-")) throw new Error("invalid start point: " + ref)
  const top = (await git(source, ["rev-parse", "--show-toplevel"], ctx.signal)).trim()
  const commit = (await git(top, ["rev-parse", "--verify", "--end-of-options", ref + "^{commit}"], ctx.signal)).trim()
  mkdirSync(dirname(dir), { recursive: true })

  let made = false
  if (executable(options.sap)) {
    const sap = await attempt(ctx.signal, run(options.sap, ["new", "--detach", dir, commit], top, ctx.signal, { SAP_TRACE: "1" }))
    if (sap.code === 0) {
      made = true
      const summary = sap.stderr.split("\n").filter((l) => /^sap: (reflink|dedupe|git worktree add)/.test(l)).join("; ")
      if (summary) say(ctx, "info", dir + ": " + summary)
    } else {
      say(ctx, "warn", "git-sap new failed, checking out with git: " + (sap.stderr.trim().split("\n").slice(-3).join("; ") || "exit " + sap.code))
      if (await registered(top, dir, ctx.signal)) await git(top, ["worktree", "remove", "--force", dir], ctx.signal)
    }
  } else say(ctx, "warn", options.sap + " is not executable, checking out with git")
  if (!made) await git(top, ["worktree", "add", "--detach", "--", dir, commit], ctx.signal)
  if (!isDir(dir)) throw new Error("the worktree was not created at " + dir)
  await seed(options, top, dir, ctx)
  return { directory: realpathSync(dir) }
}

// Only for Rust workspaces whose source checkout has built something.
async function seed(options: Options, top: string, dir: string, ctx: Context) {
  if (!options.forge || !existsSync(join(dir, "Cargo.toml")) || !isDir(join(top, "target"))) return
  const r = await attempt(ctx.signal, run(options.forge, ["worktree", "seed", top], dir, ctx.signal))
  if (r.code !== 0) say(ctx, "warn", "forge worktree seed in " + dir + ": " + (r.stderr.trim() || "exit " + r.code))
}

async function remove(input: RemoveInput, ctx: Context) {
  const dir = resolve(input.directory)
  if (!existsSync(dir)) {
    if (input.force) return
    throw new Error("Cannot check " + dir + " for changes because it is missing; remove it with force")
  }
  const common = (await git(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"], ctx.signal)).trim()
  const r = await run("git", ["worktree", "remove", ...(input.force ? ["--force"] : []), dir], common, ctx.signal)
  if (r.code !== 0) {
    const message = (r.stderr.trim() || "git worktree remove failed (exit " + r.code + ")").replace(/^fatal: /, "")
    // opencode's error type cannot be imported here; its Git strategy asks for force on the same messages.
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
  for (const key of Object.keys(o)) if (!["sap", "forge"].includes(key)) throw new Error("sap-worktrees: unknown option " + key)
  for (const key of ["sap", "forge"]) {
    if (o[key] !== undefined && (typeof o[key] !== "string" || o[key] === "")) throw new Error("sap-worktrees: " + key + " must be a path")
  }
  if (!o.sap) throw new Error("sap-worktrees: the sap option is required")
  const options = o as unknown as Options
  return {
    id: "sap",
    create: (input: CreateInput, ctx: Context) => create(options, input, ctx),
    remove: (input: RemoveInput, ctx: Context) => remove(input, ctx),
    list: (sourceDirectory: string, ctx: Context) => list(sourceDirectory, ctx),
  }
}

// opencode runs this as an Effect plugin, so log lines go through its logger into
// ~/.local/share/opencode/log/opencode.log (console output only reaches the service's journal). `effect` is a
// runtime module the opencode executable provides to plugins; nothing is installed.
type Level = "info" | "warn"
type Line = readonly [Level, string]

// Runs one strategy operation, interruptible through its AbortSignal, then logs what it reported, also when it failed.
const logged = <A>(operation: (ctx: Context) => Promise<A>) =>
  Effect.suspend(() => {
    const lines: Line[] = []
    const log = (level: Level, message: string) => lines.push([level, message])
    return Effect.tryPromise({ try: (signal: AbortSignal) => operation({ signal, log }), catch: (cause: unknown) => cause }).pipe(
      Effect.ensuring(
        Effect.forEach(
          lines,
          ([level, message]) => (level === "warn" ? Effect.logWarning("sap-worktrees: " + message) : Effect.logInfo("sap-worktrees: " + message)),
          { discard: true },
        ),
      ),
    )
  })

interface Editor {
  add(definition: {
    id: string
    create: (input: CreateInput) => unknown
    remove: (input: RemoveInput) => unknown
    list: (sourceDirectory: string) => unknown
  }): void
}

export default {
  id: "sap.worktrees",
  effect: (ctx: { options: unknown; worktree: { transform: (f: (editor: Editor) => void) => Effect.Effect<unknown, never, any> } }) =>
    Effect.suspend(() => {
      const strategy = makeStrategy(ctx.options)
      return ctx.worktree.transform((editor) =>
        editor.add({
          id: strategy.id,
          create: (input) => logged((c) => strategy.create(input, c)),
          remove: (input) => logged((c) => strategy.remove(input, c)),
          list: (sourceDirectory) => logged((c) => strategy.list(sourceDirectory, c)),
        }),
      )
    }).pipe(Effect.asVoid),
}