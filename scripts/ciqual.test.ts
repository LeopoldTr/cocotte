import { test } from "node:test"
import assert from "node:assert/strict"
import { parseCiqual, parseValue } from "./ciqual.ts"

test("ciqual values: decimal comma, less-than, traces, missing", () => {
  assert.equal(parseValue(" 0,18 "), 0.18)
  assert.equal(parseValue("109"), 109)
  assert.equal(parseValue("&lt; 0,5"), 0.25)
  assert.equal(parseValue("traces"), 0)
  assert.equal(parseValue(" - "), null)
})

test("ciqual XML parses names, sub-groups and the nutrients we keep", () => {
  const alim = "﻿<?xml version=\"1.0\" encoding=\"utf-8\" ?>\r\n<TABLE>\r\n<ALIM>\r\n <alim_code> 17270 </alim_code>\r\n <alim_nom_fr> Huile d&apos;olive vierge extra </alim_nom_fr>\r\n <alim_nom_sci missing=\" \" />\r\n <alim_grp_code> 08 </alim_grp_code>\r\n <alim_ssgrp_code> 0804 </alim_ssgrp_code>\r\n</ALIM>\r\n</TABLE>"
  const grp = "<TABLE><ALIM_GRP><alim_grp_code> 08 </alim_grp_code><alim_grp_nom_fr> matières grasses </alim_grp_nom_fr><alim_ssgrp_code> 0804 </alim_ssgrp_code><alim_ssgrp_nom_fr> huiles et graisses végétales </alim_ssgrp_nom_fr></ALIM_GRP></TABLE>"
  const row = (c: string, v: string) => `<COMPO><alim_code> 17270 </alim_code><const_code> ${c} </const_code><teneur> ${v} </teneur><min missing=" " /></COMPO>`
  const compo = `<TABLE>${[row("328", "899"), row("40000", "99,9"), row("31000", "traces"), row("10004", "&lt; 0,013"), row("25003", "0,25"), row("32000", "0"), row("34100", "-"), row("40302", "15,2"), row("327", "3700")].join("")}</TABLE>`
  assert.deepEqual(parseCiqual(alim, grp, compo), {
    "17270": {
      nom: "Huile d'olive vierge extra",
      groupe: "huiles et graisses végétales",
      kcal: 899,
      proteines: 0.25,
      glucides: 0,
      lipides: 99.9,
      sucres: 0,
      fibres: null,
      ags: 15.2,
      sel: 0.0065,
    },
  })
})
