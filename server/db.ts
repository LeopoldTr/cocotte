import { readdirSync, readFileSync } from "node:fs"
import postgres from "postgres"

export type Db = { query<T = any>(text: string, params?: unknown[]): Promise<T[]>; exec(text: string): Promise<void> }

export async function migrate(db: Db, dir = new URL("./migrations/", import.meta.url)): Promise<void> {
  await db.exec("create table if not exists migrations (nom text primary key, applique_le timestamptz not null default now())")
  const done = new Set((await db.query<{ nom: string }>("select nom from migrations")).map((r) => r.nom))
  for (const f of readdirSync(dir).filter((f) => f.endsWith(".sql")).sort()) {
    if (done.has(f)) continue
    // un seul message multi-instructions : Postgres l'exécute dans une transaction implicite (postgres.js refuse begin/commit sur le pool)
    await db.exec(`${readFileSync(new URL(f, dir), "utf8")}\ninsert into migrations (nom) values ('${f}');`)
  }
}

export function postgresDb(url: string): Db & { close(): Promise<void> } {
  const sql = postgres(url, { onnotice: () => {} })
  return {
    query: (text, params = []) => sql.unsafe(text, params as never[]) as never,
    exec: async (text) => void (await sql.unsafe(text)),
    close: () => sql.end(),
  }
}
