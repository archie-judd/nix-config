import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

const SEARCH_MODEL = process.env.PI_SEARCH_MODEL ?? "anthropic/claude-haiku-4.5";

export default function (pi: ExtensionAPI) {
  pi.registerFlag("no-web-search", {
    description: "Disable the web_search tool for this session",
    type: "boolean",
    default: false,
  });

  const register = (exposure: "direct" | "hidden") => {
    pi.registerTool({
      name: "web_search",
      label: "Web Search",
      description: "Search the web via OpenRouter's openrouter:web_search server tool using Exa and ZDR-only model routing.",
      exposure,
      parameters: Type.Object({
        query: Type.String({ description: "Web search query" }),
      }),
      async execute(_id, params, signal, _onUpdate, ctx) {
        if (pi.getFlag("no-web-search")) {
          throw new Error("web_search is disabled for this session.");
        }

        const apiKey =
          process.env.OPENROUTER_API_KEY ??
          (await ctx.modelRegistry.getProviderAuth("openrouter"))?.apiKey;

        if (!apiKey) {
          throw new Error("No OpenRouter API key found (set OPENROUTER_API_KEY or run /login openrouter).");
        }

        const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
          method: "POST",
          headers: {
            Authorization: `Bearer ${apiKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            model: SEARCH_MODEL,
            messages: [{ role: "user", content: params.query }],
            tools: [
              {
                type: "openrouter:web_search",
                parameters: { engine: "exa" },
              },
            ],
            provider: { zdr: true },
          }),
          signal,
        });

        if (!res.ok) {
          throw new Error(`OpenRouter error (${res.status}): ${(await res.text()).slice(0, 1000)}`);
        }

        const data = (await res.json()) as {
          choices?: Array<{ message?: { content?: string | null } }>;
        };
        const text = data.choices?.[0]?.message?.content?.trim() || "No results returned.";

        return { content: [{ type: "text", text }], details: {} };
      },
    });
  };

  register("direct");

  pi.on("session_start", () => {
    if (pi.getFlag("no-web-search")) {
      register("hidden");
    }
  });
}