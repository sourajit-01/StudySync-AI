"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { boundedText, getStudyMode, makeCode, normalizeCode, safeDisplayName, cleanModel, schemaForMode } = require("../validation");

test("trims text and rejects empty, oversized, and nonstrings", () => {
  assert.equal(boundedText("  test  ", 4), "test");
  for (const bad of [" ", "oversized", 12, null, ["test"]]) assert.equal(boundedText(bad, 4), null);
});
test("study mode must be one of six fixed IDs", () => {
  for (const mode of ["chat","notes","quiz","flashcards","plan","insights"]) assert.ok(getStudyMode(mode));
  for (const mode of [null, "constructor", "__proto__", "toString", "http://evil"]) assert.equal(getStudyMode(mode), null);
});
test("invite codes use normalized URL and Firestore safe input", () => {
  assert.equal(normalizeCode("  abcd-efgh-jkm9  "), "ABCDEFGHJKM9");
  for (const bad of ["ABC", "ABCDEFGHIJKL", "ABCD/EFGHJKM9", {}, "????????????"]) assert.equal(normalizeCode(bad), null);
  const sample = new Set(Array.from({length: 100}, makeCode));
  assert.equal(sample.size, 100);
  for (const code of sample) assert.equal(normalizeCode(code), code);
});
test("group names reject control characters and model overrides reject URLs", () => {
  assert.equal(safeDisplayName(" Study group  "), "Study group");
  assert.equal(safeDisplayName("ab\ncd"), null);
  assert.equal(cleanModel("gemini-3.5-flash-lite"), "gemini-3.5-flash-lite");
  assert.equal(cleanModel("gemini-3.5-flash-lite?key=x"), null);
});

test("quiz and flashcard schemas match the Flutter parser", () => {
  const quiz = schemaForMode("quiz").properties.questions.items;
  assert.deepEqual(quiz.required, ["question", "options", "answer", "explanation"]);
  const cards = schemaForMode("flashcards").properties.flashcards.items;
  assert.deepEqual(cards.required, ["front", "back"]);
  assert.equal(schemaForMode("chat"), null);
});
