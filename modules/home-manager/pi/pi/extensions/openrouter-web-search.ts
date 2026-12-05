import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

const SEARCH_MODEL = process.env.OPENROUTER_SEARCH_MODEL ?? "google/gemini-3.8-flash";

export default function (pi: ExtensionAPI) {
  pi.registerTool({
    name: "or_web_search",
    label: "OpenRouter Web Search",
    description: "Search the web via OpenRouter's openrouter:web_search server tool.",
    parameters: Type.Object({
      query: Type.String({ description: "Web search query" }),
      max_results: Type.Optional(Type.Integer({ minimum: 1, maximum: 25 })),
      engine: Type.Optional(
        Type.Union([
          Type.Literal("auto"),
          Type.Literal("native"),
          Type.Literal("exa"),
          Type.Literal("parallel"),
          Type.Literal("perplexity"),
          Type.Literal("firecrawl"),
        ]),
      ),
    }),
    async execute(_id, params, signal, _onUpdate, ctx) {
      const apiKey =
        process.env.OPENROUTER_API_KEY ??
        (await ctx.modelRegistry.getProviderAuth("openrouter"))?.apiKey;

      if (!apiKey) {
        throw new Error("No OpenRouter API key found (set OPENROUTER_API_KEY or run /login openrouter).");
      }

      const toolParams: Record<string, unknown> = {};
      if (params.max_results) toolParams.max_results = params.max_results;
      if (params.engine) toolParams.engine = params.engine;

      const res = await fetch("https://openrouter.ai/api/v1/responses", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${apiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          model: SEARCH_MODEL,
          input: `Search the web and return the relevant findings with source titles and URLs:\n\n${params.query}`,
          tools: [
            {
              type: "openrouter:web_search",
              ...(Object.keys(toolParams).length ? { parameters: toolParams } : {}),
            },
          ],
        }),
        signal,
      });

      if (!res.ok) {
        throw new Error(`OpenRouter error (${res.status}): ${(await res.text()).slice(0, 1000)}`);
      }

      const data = (await res.json()) as {
        output?: Array<{ type: string; content?: Array<{ type: string; text?: string }> }>;
      };
      const text =
        data.output
          ?.filter((i) => i.type === "message")
          .flatMap((i) => i.content ?? [])
          .filter((p) => p.type === "output_text" && p.text)
          .map((p) => p.text)
          .join("\n") || "No results returned.";

      return { content: [{ type: "text", text }], details: {} };
    },
  });
}
