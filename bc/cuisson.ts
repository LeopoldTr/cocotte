import { etapes as msg } from "./messages/etapes.ts"
import { enFrancais } from "./messages.ts"
import type { Texte } from "./messages.ts"

// Une recette générée cuit au four, au feu ou à la vapeur : le micro-ondes réchauffe au jour J, fait fondre ou décongèle, mais ne cuit pas un plat de la session.

const MICRO_ONDES = /micro.?ond/iu
// le verbe, pas « riz cuit » qui dit ce qu'on range ; « réchauffer », « faire fondre » et « décongeler » restent permis
const CUIRE = /\b(?:cuire|cuisson)\b/iu

export const cuissonsAuMicroOndesT = (r: { etapes: { texte: string }[] }): Texte[] =>
  r.etapes.flatMap((e, i) => (MICRO_ONDES.test(e.texte) && CUIRE.test(e.texte) ? [msg.microOndes(i)] : []))

export const cuissonsAuMicroOndes = (r: { etapes: { texte: string }[] }): string[] => enFrancais(cuissonsAuMicroOndesT(r))
