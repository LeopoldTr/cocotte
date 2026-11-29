import { readFileSync, writeFileSync } from "node:fs"
import { join } from "node:path"

export type CiqualFood = {
  nom: string
  groupe: string
  kcal: number | null
  proteines: number | null
  glucides: number | null
  lipides: number | null
  sucres: number | null
  fibres: number | null
  ags: number | null
  sel: number | null
}

type Nutrient = Exclude<keyof CiqualFood, "nom" | "groupe">

// Protéines N x 6.25 (25003) : c'est la valeur dont CIQUAL dérive l'énergie UE (328).
const CONSTS: Record<string, Nutrient> = {
  "328": "kcal",
  "25003": "proteines",
  "31000": "glucides",
  "40000": "lipides",
  "32000": "sucres",
  "34100": "fibres",
  "40302": "ags",
  "10004": "sel",
}

const ENTITIES: Record<string, string> = { "&lt;": "<", "&gt;": ">", "&amp;": "&", "&apos;": "'", "&quot;": '"' }
const decode = (s: string) => s.replace(/&(lt|gt|amp|apos|quot);/g, (e) => ENTITIES[e]).trim()

export function parseValue(raw: string): number | null {
  const v = decode(raw).replace(",", ".")
  if (v === "-") return null
  if (v === "traces") return 0
  // ponytail: "< x" pris à x/2, convention courante faute de mieux
  if (v.startsWith("<")) return Number(v.slice(1)) / 2
  return Number(v)
}

const records = (xml: string, tag: string) => xml.split(`<${tag}>`).slice(1)
const field = (block: string, tag: string) => decode(block.match(new RegExp(`<${tag}>([^<]*)</${tag}>`))?.[1] ?? "")

export function parseCiqual(alimXml: string, grpXml: string, compoXml: string): Record<string, CiqualFood> {
  const groups = new Map<string, string>()
  for (const b of records(grpXml, "ALIM_GRP")) {
    groups.set(field(b, "alim_grp_code"), field(b, "alim_grp_nom_fr"))
    groups.set(field(b, "alim_ssgrp_code"), field(b, "alim_ssgrp_nom_fr"))
  }
  const foods: Record<string, CiqualFood> = {}
  for (const b of records(alimXml, "ALIM")) {
    const groupe = groups.get(field(b, "alim_ssgrp_code")) ?? groups.get(field(b, "alim_grp_code")) ?? ""
    foods[field(b, "alim_code")] = {
      nom: field(b, "alim_nom_fr"),
      groupe,
      kcal: null,
      proteines: null,
      glucides: null,
      lipides: null,
      sucres: null,
      fibres: null,
      ags: null,
      sel: null,
    }
  }
  const row = /<alim_code>([^<]*)<\/alim_code>\s*<const_code>([^<]*)<\/const_code>\s*<teneur>([^<]*)<\/teneur>/g
  for (const [, code, constCode, teneur] of compoXml.matchAll(row)) {
    const key = CONSTS[constCode.trim()]
    const food = foods[code.trim()]
    if (key && food) food[key] = parseValue(teneur)
  }
  return foods
}

if (import.meta.main) {
  const dir = process.argv[2] ?? join(process.env.HOME ?? "", "Code/nutripal/data/raw/ciqual")
  const read = (name: string) => readFileSync(join(dir, `${name}_2025_11_03.xml`), "utf8")
  const foods = parseCiqual(read("alim"), read("alim_grp"), read("compo"))
  const out = new URL("../data/ciqual.json", import.meta.url)
  writeFileSync(out, JSON.stringify(foods, null, 1) + "\n")
  console.log(`${Object.keys(foods).length} aliments → data/ciqual.json`)
}
