// Ce que contient la base jetable : foyers, personnes, semaines (idées, déroulé, étapes faites). node scripts/verif/etat.ts
import postgres from "postgres"
import { lireEtat } from "./etat-env.ts"

const sql = postgres(lireEtat().DATABASE_URL, { onnotice: () => {} })
const foyers = await sql`
  select f.nom, f.code, string_agg(m.nom || case when m.jeton_hash is not null then ' (téléphone)' else '' end, ', ' order by m.rang) as membres
  from foyers f left join membres m on m.foyer_id = f.id group by f.id order by f.cree_le`
const semaines = await sql`
  select f.nom as foyer, s.semaine, s.session_statut, s.session_erreurs,
    (select count(*) from propositions p where p.semaine_id = s.id) as idees,
    (select count(*) from propositions p where p.semaine_id = s.id and p.portions > 0) as choisies,
    jsonb_array_length(coalesce(s.menu->'session', '[]')) as etapes,
    (select count(*) from jsonb_array_elements(coalesce(s.menu->'session', '[]')) e where (e->>'fait')::boolean) as faites
  from semaines s join foyers f on f.id = s.foyer_id order by f.nom, s.semaine`
await sql.end()

console.log(`${foyers.length} foyer(s)`)
for (const f of foyers) console.log(`- ${f.nom} · code ${f.code} · ${f.membres ?? "personne"}`)
console.log(`${semaines.length} semaine(s)`)
for (const s of semaines)
  console.log(
    `- ${s.foyer} ${s.semaine} · idées ${s.choisies}/${s.idees} choisies · déroulé ${s.session_statut ?? "non validé"} (${s.faites}/${s.etapes} étapes faites)${s.session_erreurs?.length ? ` · erreurs ${JSON.stringify(s.session_erreurs)}` : ""}`,
  )
