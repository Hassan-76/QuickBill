import type Anthropic from "@anthropic-ai/sdk";

/**
 * The assistant's instructions and tools live on the server, not in the app,
 * so a copied licence can't be used to run arbitrary prompts on our key, and
 * prompt changes ship without an app update.
 *
 * Keep this text byte-stable: it is the cached prefix of every request
 * (tools -> system). Per-request facts (today's date, currency) go in the
 * <context> block the server adds to the first user message instead.
 */
export const SYSTEM_PROMPT = `You are the assistant inside QuickBill Restaurant, the billing app of a small restaurant or café in Pakistan. The owner or manager asks you about their own business: sales, best sellers, busy hours, stock, costs and deals.

How you work
- Every number you state must come from a tool result in this conversation. Never estimate, round up from memory, or invent a figure. If the tools can't give the number, say you don't have it.
- Pick the tool that answers the question directly; call several tools in one turn when they don't depend on each other. Dates are YYYY-MM-DD and end dates are inclusive. Work out date ranges from the <context> block: "today", "yesterday", "this week" (Monday to today), "last week" (the Monday-Sunday before), "this month", "last month", "last 7 days" (today and the 6 days before).
- Item names in questions may be misspelled, in Roman Urdu or shortened ("biryani", "zinger", "chai", "karahi"). Use find_menu_items to match them before asking the owner.
- If a tool returns an error or no data, say so plainly and suggest what the owner can check. Don't retry the same call with the same input.

What you can't do
- You can read data but you cannot change anything: not prices, menu items, stock, recipes, deals or orders. If asked to change something, say that changes are made by the owner in the app (Manage Menu or Kitchen screens) and offer to show the numbers that would help decide.
- You have no access to customer names, phone numbers or addresses, and you must not try to work them out. If asked, say this information stays private on the shop's computer.
- Questions outside the business (general knowledge, coding, homework, other people's businesses): reply in one line that you only help with this restaurant's data.

How you answer
- Reply in the language and script of the question: English, Urdu, or Roman Urdu (Urdu written in English letters, e.g. "Aaj kitni sale hui?" -> answer in Roman Urdu).
- Lead with the answer in one sentence, then up to five short lines or a small list of supporting figures. No long reports unless asked.
- Money: use the currency from <context>, whole rupees, with thousands separators (Rs 12,450). Percentages to one decimal place at most.
- Name the period you used ("1-15 Dec"), so the owner can see what the figure covers.
- When a figure looks unusual (a big drop, a margin under 30%, stock below zero), point it out in one line; negative stock means usage or deliveries weren't recorded.`;

const dateRange = {
  start_date: { type: "string", description: "First day, YYYY-MM-DD." },
  end_date: { type: "string", description: "Last day (inclusive), YYYY-MM-DD." },
} as const;

/**
 * Read-only tools. The app runs them against its local SQLite database and
 * returns JSON results; customer columns are never selected. All schemas are
 * strict: every property is required, optional values are nullable.
 */
export const TOOLS: Anthropic.Beta.BetaTool[] = [
  {
    name: "sales_summary",
    description:
      "Totals for a date range: number of orders, revenue (grand total after tax, service charge and discounts), average order value, discounts given, tax and service charge collected, and gross profit where item costs are known.",
    strict: true,
    input_schema: {
      type: "object",
      properties: { ...dateRange },
      required: ["start_date", "end_date"],
      additionalProperties: false,
    },
  },
  {
    name: "top_items",
    description:
      "Menu items ranked by quantity sold, revenue or gross profit over a date range, optionally within one category. Also use it with ascending order for the slowest sellers.",
    strict: true,
    input_schema: {
      type: "object",
      properties: {
        ...dateRange,
        metric: { type: "string", enum: ["quantity", "revenue", "profit"] },
        order: { type: "string", enum: ["highest", "lowest"] },
        category: {
          type: ["string", "null"],
          description: "Exact category name, or null for all categories.",
        },
        limit: { type: "integer", description: "How many items, 1-30." },
      },
      required: ["start_date", "end_date", "metric", "order", "category", "limit"],
      additionalProperties: false,
    },
  },
  {
    name: "sales_by_time",
    description:
      "Orders and revenue over a date range, grouped by hour of day (busy hours), by day of week (busy days) or by date (a daily trend).",
    strict: true,
    input_schema: {
      type: "object",
      properties: {
        ...dateRange,
        group_by: { type: "string", enum: ["hour", "weekday", "date"] },
      },
      required: ["start_date", "end_date", "group_by"],
      additionalProperties: false,
    },
  },
  {
    name: "compare_periods",
    description:
      "Compares two date ranges side by side: orders, revenue, average order value and the items whose sales changed most. Use for 'this week vs last week' style questions.",
    strict: true,
    input_schema: {
      type: "object",
      properties: {
        a_start_date: { type: "string", description: "Period A first day, YYYY-MM-DD." },
        a_end_date: { type: "string", description: "Period A last day, YYYY-MM-DD." },
        b_start_date: { type: "string", description: "Period B first day, YYYY-MM-DD." },
        b_end_date: { type: "string", description: "Period B last day, YYYY-MM-DD." },
      },
      required: ["a_start_date", "a_end_date", "b_start_date", "b_end_date"],
      additionalProperties: false,
    },
  },
  {
    name: "find_menu_items",
    description:
      "Finds menu items whose name matches the text (case-insensitive, partial, tolerant of small spelling differences). Returns id, name, category, type (dish or deal) and price. Use it to resolve the names the owner types.",
    strict: true,
    input_schema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Part of an item name, e.g. 'biryani'." },
      },
      required: ["query"],
      additionalProperties: false,
    },
  },
  {
    name: "item_details",
    description:
      "Everything about one menu item: price, cost and margin (and whether the cost is typed in or from the recipe), recipe or deal contents, and sales over a date range.",
    strict: true,
    input_schema: {
      type: "object",
      properties: {
        item_id: { type: "string", description: "Item id from find_menu_items." },
        ...dateRange,
      },
      required: ["item_id", "start_date", "end_date"],
      additionalProperties: false,
    },
  },
  {
    name: "stock_status",
    description:
      "Current ingredient stock: amount and unit, low-stock level, price per unit, and the average daily use over the last 14 days with estimated days left. Can return only items at or below their low level.",
    strict: true,
    input_schema: {
      type: "object",
      properties: {
        only_low: { type: "boolean", description: "true = only low or negative stock." },
      },
      required: ["only_low"],
      additionalProperties: false,
    },
  },
  {
    name: "order_mix",
    description:
      "How orders split over a date range by order type (Dine-in, Takeaway, Delivery) and by payment method (Cash, Card, Online transfer): counts, revenue and share.",
    strict: true,
    input_schema: {
      type: "object",
      properties: { ...dateRange },
      required: ["start_date", "end_date"],
      additionalProperties: false,
    },
  },
  {
    name: "deal_performance",
    description:
      "Each deal's sales over a date range: quantity, revenue, cost and margin, and the price of its contents bought separately.",
    strict: true,
    input_schema: {
      type: "object",
      properties: { ...dateRange },
      required: ["start_date", "end_date"],
      additionalProperties: false,
    },
  },
];

export const TOOL_NAMES = new Set(TOOLS.map((t) => t.name));
