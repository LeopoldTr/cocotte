import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { chmodSync, mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { after, test } from "node:test"

const gate = resolve(import.meta.dirname, "flutter-gate.sh")
const dossiers: string[] = []
after(() => dossiers.forEach((d) => rmSync(d, { recursive: true })))

// Le gate dans un dossier jetable, avec de faux flutter et docker : [test] est ce que fait « flutter test », $R son rapport
function lancer(test: string, { ci = false, exec = 'shift 3; cd "$RACINE" && "$@"' } = {}) {
  const d = mkdtempSync(join(tmpdir(), "gate-"))
  dossiers.push(d)
  mkdirSync(join(d, "app"))
  mkdirSync(join(d, "bin"))
  const poser = (nom: string, corps: string) => {
    writeFileSync(join(d, "bin", nom), `#!/bin/sh\n${corps}\n`)
    chmodSync(join(d, "bin", nom), 0o755)
  }
  poser("flutter", `[ "$1" = test ] || exit 0\nfor a; do case $a in json:*) R=\${a#json:} ;; esac; done\n${test}`)
  poser("docker", `case $1 in\n ps) echo c1 ;;\n inspect) echo "$RACINE=/work " ;;\n exec) shift; ${exec} ;;\nesac`)
  const env: NodeJS.ProcessEnv = { ...process.env, PATH: `${join(d, "bin")}:${process.env.PATH}`, CI: ci ? "true" : "" }
  const r = spawnSync("sh", ["-c", 'RACINE=$(pwd); export RACINE; exec sh "$0"', gate], { cwd: d, env, encoding: "utf8" })
  return { code: r.status, erreur: r.stderr, restes: readdirSync(join(d, "app/build")) }
}

const REUSSI = `echo '{"success":true,"type":"done","time":9}' > "$R"`

for (const ci of [false, true]) {
  const ou = ci ? "in CI" : "in the hook"

  test(`the gate passes ${ou} when every test ran, and leaves nothing behind`, () => {
    const r = lancer(REUSSI, { ci })
    assert.deepEqual([r.code, r.restes], [0, []], r.erreur)
  })

  test(`the gate fails ${ou} when a killed flutter test still returns 0`, () => {
    assert.notEqual(lancer(`echo '{"type":"testStart"}' > "$R"; exit 0`, { ci }).code, 0)
    assert.notEqual(lancer("exit 0", { ci }).code, 0)
    assert.notEqual(lancer("kill -9 $$", { ci }).code, 0)
  })

  test(`the gate fails ${ou} when a test fails`, () => {
    assert.notEqual(lancer(`echo '{"success":false,"type":"done","time":9}' > "$R"; exit 1`, { ci }).code, 0)
  })
}

test("the gate fails when the container dies and docker exec returns 0", () => {
  const r = lancer(REUSSI, { exec: "exit 0" })
  assert.notEqual(r.code, 0)
  assert.match(r.erreur, /interrompu/)
})
