import { ChatMessageDB, LocalMessage } from "./types";

// Comparator ordering items by their `created_at` timestamp ascending.
export function compareByCreatedAt(
  a: { created_at: string },
  b: { created_at: string }
): number {
  return a.created_at < b.created_at ? -1 : a.created_at > b.created_at ? 1 : 0;
}

// Generate a unique local id for optimistic UI rows.
export function genLocalId(prefix: string): string {
  return `${prefix}-${Date.now()}-${Math.random().toString(36).slice(2, 9)}`;
}

// Map DB rows to local messages and order them oldest-first for display.
export function mapRowsToLocalAsc(rows: ChatMessageDB[] | null): LocalMessage[] {
  const mapped = (rows || []).map((r) => ({ ...r, pending: false })) as LocalMessage[];
  mapped.reverse();
  return mapped;
}

// Build a non-pending bot message for the current user.
export function makeBotMessage(
  userId: string | null,
  message: string,
  createdAt: string = new Date().toISOString()
): LocalMessage {
  return {
    id: genLocalId("local-bot"),
    sender: "bot",
    message,
    user_id: userId,
    created_at: createdAt,
    pending: false,
  };
}

// POST a JSON payload to a webhook endpoint.
export function postJson(url: string, body: unknown): Promise<Response> {
  return fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}
