export const EPS = 1e-9
export const DAY = 86_400_000

export const norm = (s: string): string =>
  s
    .toLowerCase()
    .replace(/œ/g, "oe")
    .replace(/æ/g, "ae")
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim()

export const has = (text: string, term: string): boolean => (" " + norm(text)).includes(" " + norm(term))

export const num = (n: number, digits = 2) => n.toFixed(digits).replace(".", ",")
export const round = (n: number, digits: number) => Math.round(n * 10 ** digits) / 10 ** digits
export const round2 = (n: number) => round(n, 2)
export const DAYS = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
export const short = (n: number) => String(n < 10 ? +n.toFixed(1) : Math.round(n)).replace(".", ",")
export const pieces = (n: number) => `${short(n)} pièce${n >= 2 ? "s" : ""}`
export const duplicates = (xs: string[]) => [...new Set(xs.filter((x, i) => xs.indexOf(x) !== i))]
