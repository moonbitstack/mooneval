name = "moonbitstack/mooneval"

version = "0.1.1"

readme = "README.md"

repository = "https://github.com/moonbitstack/mooneval"

license = "Apache-2.0"

keywords = [
  "eval",
  "evaluation",
  "llm",
  "agent",
  "rag",
  "trajectory",
  "regression",
  "moonbit",
]

description = "Offline and CI evaluation suite for AI agents and LLMs: datasets, deterministic/RAG/trajectory/LLM-as-Judge scorers, statistical regression testing, and OTLP export."

import {
  "moonbitstack/moontest@0.1.1",
  "moonbitstack/moonmuse@0.3.4",
  "moonbitstack/moonstat@0.1.1",
  "moonbitstack/mooncsv@0.1.0",
  "moonbitstack/moonjson@0.5.3",
  "moonbitstack/mooncli@0.1.0",
  "moonbitstack/moontel@0.3.7",
}

source = "src"
