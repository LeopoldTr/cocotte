-- Les assistants (Claude, ChatGPT…) connectés au MCP d'un membre par OAuth : clients enregistrés, code donné par l'app, codes d'autorisation, jetons
create table oauth_clients (
  id text primary key,
  nom text not null,
  redirect_uris jsonb not null,
  cree_le timestamptz not null default now(),
  -- posé à la première émission de jetons : un client jamais autorisé est purgé, un client révoqué reste reconnu
  autorise_le timestamptz
);

create table codes_assistant (
  code_hash text primary key,
  membre_id uuid not null references membres on delete cascade,
  expire timestamptz not null
);

create table oauth_codes (
  code_hash text primary key,
  client_id text not null references oauth_clients on delete cascade,
  membre_id uuid not null references membres on delete cascade,
  redirect_uri text not null,
  challenge text not null,
  expire timestamptz not null
);

create table jetons_assistant (
  hash text primary key,
  type text not null check (type in ('acces', 'rafraichir')),
  client_id text not null references oauth_clients on delete cascade,
  membre_id uuid not null references membres on delete cascade,
  expire timestamptz not null,
  cree_le timestamptz not null default now()
);
create index on jetons_assistant (membre_id);
