"use strict";
const { randomBytes } = require("node:crypto");

const modes = Object.freeze({
  chat: "Tutor the learner clearly. Use Markdown, use fenced code for code, show intermediate steps when useful, and acknowledge uncertainty.",
  notes: "Write organized study notes in Markdown. Follow the requested format and distinguish what the supplied material states from assumptions.",
  quiz: "Generate a study quiz, checking that correct answers and explanations align. When the request includes a JSON structure, output only that JSON with no Markdown or commentary.",
  flashcards: "Create concise, distinct question-answer flashcards. When the request includes a JSON structure, output only that JSON with no Markdown or commentary.",
  plan: "Create a realistic study schedule given the learner's subjects, time, and deadlines. When the request includes a JSON structure, output only that JSON.",
  insights: "Summarize the supplied learning metrics and suggest practical next steps. Do not fabricate missing measurements or assert causal findings.",
});

function boundedText(value, max, min = 1) {
  if (typeof value !== "string") return null;
  const result = value.trim();
  if (result.length < min || result.length > max || Buffer.byteLength(result, "utf8") > max * 3) return null;
  return result;
}

function getStudyMode(mode) {
  return typeof mode === "string" && Object.hasOwn(modes, mode) ? modes[mode] : null;
}

function schemaForMode(mode) {
  const stringType = { type: "string" };
  if (mode === "quiz") {
    return { type: "object", required: ["questions"], properties: {
      questions: { type: "array", minItems: 1, maxItems: 20, items: {
        type: "object", required: ["question", "options", "answer", "explanation"],
        properties: {
          question: stringType, options: { type: "array", maxItems: 6, items: stringType },
          answer: stringType, explanation: stringType,
        },
      } },
    } };
  }
  if (mode === "flashcards") {
    return { type: "object", required: ["flashcards"], properties: {
      flashcards: { type: "array", minItems: 1, maxItems: 30, items: {
        type: "object", required: ["front", "back"],
        properties: { front: stringType, back: stringType },
      } },
    } };
  }
  return null;
}

const alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
function makeCode() {
  return [...randomBytes(12)].map(byte => alphabet[byte & 31]).join("");
}

function normalizeCode(code) {
  if (typeof code !== "string" || code.length > 25) return null;
  const value = code.trim().toUpperCase().replace(/[-\s]/g, "");
  return /^[0-9A-HJKMNP-TV-Z]{12}$/.test(value) ? value : null;
}

function safeDisplayName(value) {
  const name = boundedText(value, 80, 2);
  return name && !/[\u0000-\u001f\u007f]/u.test(name) ? name : null;
}

function cleanModel(name) {
  return typeof name === "string" && /^gemini-[a-z0-9.-]{2,64}$/.test(name) ? name : null;
}

module.exports = { boundedText, getStudyMode, makeCode, normalizeCode, safeDisplayName, cleanModel, schemaForMode };
