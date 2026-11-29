-- une personne du foyer n'a pas forcément de téléphone (enfants, conjoint pas encore inscrit) ; son profil dit ce qu'elle mange et quand
alter table membres alter column jeton_hash drop not null;
alter table membres add column profil jsonb not null default '{"part": 1, "regime": "omnivore", "sans_porc": false, "allergenes": [], "repas": ["maison", "maison", "maison", "maison", "maison", "maison", "maison", "maison", "maison", "maison", null, null, null, null], "micro_ondes": true}';

-- les exclusions du foyer passent dans les préférences de chacun
update membres m set preferences = m.preferences || jsonb_build_object(
  'exclus', coalesce(m.preferences->'exclus', '[]') || coalesce((select jsonb_agg(x) from jsonb_array_elements(f.reglages->'exclus') x where not coalesce(m.preferences->'exclus', '[]') @> jsonb_build_array(x)), '[]'),
  'a_eviter', coalesce(m.preferences->'a_eviter', '[]') || coalesce((select jsonb_agg(x) from jsonb_array_elements(f.reglages->'a_eviter') x where not coalesce(m.preferences->'a_eviter', '[]') @> jsonb_build_array(x)), '[]')
)
from foyers f where f.id = m.foyer_id;

-- l'objectif de portions se calcule d'après les repas de chacun ; les foyers existants ont déjà fait leur accueil
update foyers f set reglages = (f.reglages - 'exclus' - 'a_eviter' - 'portions_semaine') || jsonb_build_object(
  'cuisiniers', greatest(1, least(2, (select count(*) from membres where foyer_id = f.id))),
  'jour_session', 7,
  'congelateur', null,
  'pret', true
);

-- l'activité récente du foyer ; membre est le prénom au moment de l'événement
create table evenements (
  id bigint generated always as identity primary key,
  foyer_id uuid not null references foyers on delete cascade,
  membre text not null,
  type text not null,
  details jsonb not null default '{}',
  cree_le timestamptz not null default now()
);
