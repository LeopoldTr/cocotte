// La page où l'on recopie le code de l'app pour connecter son assistant
const echapper = (s: string) => s.replace(/[&<>"']/g, (ch) => `&#${ch.charCodeAt(0)};`)

type Page = { refus: string } | { client: string; champs: Record<string, string | undefined>; vers: string; erreur?: string }
// le nom d'un client est libre : c'est l'adresse de retour qui dit à qui part l'accès
const CONNUS = ["claude.ai", "claude.com", "chatgpt.com", "localhost", "127.0.0.1", "[::1]"]
const connu = (hote: string) => CONNUS.some((c) => hote === c || hote.startsWith(`${c}:`))

export function pageAutoriser(p: Page) {
  const corps =
    "refus" in p
      ? `<p class="erreur">${echapper(p.refus)}</p>`
      : `<p><strong>${echapper(p.client)}</strong> demande à rédiger les recettes de ton foyer et à les ajouter à tes semaines.</p>
<p>Une fois le code validé, l'accès est envoyé à <strong>${echapper(p.vers)}</strong>.</p>
${connu(p.vers) ? "" : `<p class="erreur">Ce n'est pas l'adresse de Claude ni de ChatGPT : ne continue que si tu as lancé cette connexion toi-même, depuis ton assistant.</p>`}
<p>Dans l'app, onglet <strong>Foyer</strong> → <strong>Connecter ton assistant</strong>, puis recopie le code ici.</p>
${p.erreur ? `<p class="erreur">${echapper(p.erreur)}</p>` : ""}
<form method="post" action="/oauth/autoriser">
${Object.entries(p.champs)
  .filter(([, v]) => v !== undefined)
  .map(([k, v]) => `<input type="hidden" name="${echapper(k)}" value="${echapper(v ?? "")}">`)
  .join("\n")}
<label for="code">Code</label>
<input id="code" name="code" autocomplete="one-time-code" autocapitalize="characters" placeholder="ABCD-EFGH" required autofocus>
<button type="submit">Connecter</button>
</form>`
  return `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Cocotte — connecter ton assistant</title>
<style>
  body { font: 17px/1.55 system-ui, sans-serif; color: #1d2a24; background: #fbf8f2; max-width: 480px; margin: 0 auto; padding: 32px 16px 64px; }
  h1 { color: #1f4d3a; line-height: 1.25; }
  label { display: block; font-weight: 600; margin: 24px 0 8px; }
  input#code { box-sizing: border-box; width: 100%; font: 600 24px/1.2 ui-monospace, monospace; letter-spacing: 0.15em; padding: 12px; border: 2px solid #c9d6cf; border-radius: 12px; text-transform: uppercase; }
  button { margin-top: 16px; width: 100%; min-height: 48px; font: 600 17px system-ui, sans-serif; color: #fff; background: #1f4d3a; border: 0; border-radius: 24px; }
  .erreur { color: #a3261b; font-weight: 600; }
</style>
</head>
<body>
<h1>Connecter ton assistant à Cocotte</h1>
${corps}
</body>
</html>`
}
