import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"
import { targetWeek } from "./bc/calendrier.ts"
import { catalogLines, searchCiqual } from "./bc/catalogue.ts"
import { check } from "./bc/check.ts"
import type { Data, Menu } from "./bc/types.ts"

function load(root: string, week: string) {
  const read = (path: string) => {
    try {
      return JSON.parse(readFileSync(join(root, path), "utf8"))
    } catch (e) {
      throw new Error(`${path} : ${(e as Error).message}`)
    }
  }
  const history = readdirSync(join(root, "menus"))
    .filter((f) => /^\d{4}-W\d{2}\.json$/.test(f) && f < `${week}.json`)
    .sort()
    .map((f) => read(join("menus", f)) as Menu)
  const data: Data = {
    catalog: read("data/ingredients.json"),
    reference: read("data/reference.json"),
    foyer: read("data/foyer.json"),
    ciqual: read("data/ciqual.json"),
    history,
  }
  const file = join("menus", `${week}.json`)
  return { data, file, menu: existsSync(join(root, file)) ? (read(file) as Menu) : undefined }
}

export function main(argv: string[], root = dirname(fileURLToPath(import.meta.url)), today = new Date()): number {
  const [cmd, ...args] = argv
  const week = args.find((a) => /^\d{4}-W\d{2}$/.test(a)) ?? targetWeek(today)
  const { data, file, menu } = load(root, week)
  if (cmd === "ciqual") {
    for (const [code, f] of searchCiqual(data.ciqual, args.join(" "))) console.log(`${code.padEnd(6)} ${f.nom} (${f.groupe}) · ${Math.round(f.kcal ?? 0)} kcal`)
    return 0
  }
  if (cmd === "catalogue") {
    console.log(catalogLines(data.catalog, data.ciqual, args.join(" ")).join("\n"))
    return 0
  }
  if (cmd === "check") {
    if (!menu) throw new Error(`${file} introuvable`)
    const r = check(menu, data)
    console.log(r.out)
    if (r.errors.length) return 1
    writeFileSync(join(root, file), JSON.stringify({ ...menu, estime: r.paid }, null, 2) + "\n")
    return 0
  }
  console.log("usage : node bc.ts check [YYYY-Www] | catalogue [terme] | ciqual <terme>")
  return 2
}

if (import.meta.main) process.exitCode = main(process.argv.slice(2))
