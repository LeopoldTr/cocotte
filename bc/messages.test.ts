import { test } from "node:test"
import assert from "node:assert/strict"
import { langueDe } from "./messages.ts"

test("the language follows Accept-Language by q-value, regional tags count as their language, anything else is French", () => {
  assert.equal(langueDe(undefined), "fr")
  assert.equal(langueDe(""), "fr")
  assert.equal(langueDe("fr"), "fr")
  assert.equal(langueDe("en"), "en")
  assert.equal(langueDe("en-GB"), "en")
  assert.equal(langueDe("EN-us"), "en")
  assert.equal(langueDe("fr-CA,fr;q=0.9,en;q=0.8"), "fr")
  assert.equal(langueDe("en-US,en;q=0.9,fr;q=0.8"), "en")
  assert.equal(langueDe("fr;q=0.5, en;q=0.9"), "en")
  assert.equal(langueDe("de-DE,de;q=0.9,en;q=0.8"), "en")
  assert.equal(langueDe("de, es;q=0.5"), "fr")
  assert.equal(langueDe("*"), "fr")
  assert.equal(langueDe("en;q=0, fr;q=0.1"), "fr")
  assert.equal(langueDe("en;q=abc"), "en")
  assert.equal(langueDe("en;q=1.5.2, fr"), "fr")
})
