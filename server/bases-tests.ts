// Les bases PGlite des tests, chargées d'une copie : créer et migrer une base dans chaque fichier de test lui coûtait 1 Go,
// et cinq fichiers en parallèle dépassaient à eux seuls les 6 Go des runners (l'exécuteur a été tué trois fois le 2026-12-29).
import { createHash } from "node:crypto"
import { mkdirSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs"
import { after } from "node:test"
import { PGlite } from "@electric-sql/pglite"
import { migrate, type Db } from "./db.ts"

const MIGRATIONS = new URL("./migrations/", import.meta.url)
const DOSSIER = new URL("../node_modules/.cache/bases-tests/", import.meta.url)

// une migration ou une version de PGlite qui change donne d'autres copies
const empreinte = () => {
  const h = createHash("sha256").update(readFileSync(new URL("../node_modules/@electric-sql/pglite/package.json", import.meta.url)))
  for (const f of readdirSync(MIGRATIONS).sort()) h.update(f).update(readFileSync(new URL(f, MIGRATIONS)))
  return h.digest("hex").slice(0, 16)
}

const enDb = (pg: PGlite): Db => ({ query: async (text, params = []) => (await pg.query(text, params)).rows as never, exec: async (text) => void (await pg.exec(text)) })

const lire = (nom: string) => {
  try {
    return readFileSync(new URL(nom, DOSSIER))
  } catch {
    return null
  }
}

async function preparer(cle: string) {
  mkdirSync(DOSSIER, { recursive: true })
  for (const f of readdirSync(DOSSIER)) if (f.endsWith(".tar") && !f.startsWith(cle)) rmSync(new URL(f, DOSSIER), { force: true })
  const pg = new PGlite()
  // posée par renommage : deux fichiers de test qui la préparent ensemble ne se lisent jamais à moitié
  const poser = async (nom: string) => {
    const provisoire = new URL(`${nom}.${process.pid}`, DOSSIER)
    writeFileSync(provisoire, Buffer.from(await (await pg.dumpDataDir("none")).arrayBuffer()))
    renameSync(provisoire, new URL(nom, DOSSIER))
  }
  await poser(`${cle}-vide.tar`)
  await migrate(enDb(pg))
  await poser(`${cle}-migree.tar`)
  await pg.close()
}

// une base laissée ouverte retient node par ses minuteurs : le fichier fini gardait sa mémoire dix secondes, ou ne finissait jamais
const ouvertes: PGlite[] = []
if (!import.meta.main) after(() => Promise.all(ouvertes.map((pg) => pg.close())))

async function charger(genre: "vide" | "migree"): Promise<Db> {
  const cle = empreinte()
  const nom = `${cle}-${genre}.tar`
  if (!lire(nom)) await preparer(cle)
  const pg = await PGlite.create({ loadDataDir: new Blob([readFileSync(new URL(nom, DOSSIER))]) })
  ouvertes.push(pg)
  return enDb(pg)
}

export const baseMigree = () => charger("migree")
// pour les tests qui appliquent eux-mêmes une partie des migrations
export const baseVide = () => charger("vide")

// lancé par « npm test » avant les tests : la copie est prête quand ils partent en parallèle
if (import.meta.main) {
  const cle = empreinte()
  if (!lire(`${cle}-migree.tar`)) await preparer(cle)
}
