export type Todo = {
  id: string;
  title: string;
  description: string;
  completed: boolean;
  user_id?: string;
  created_at?: string;
};

export type ChatMessageDB = {
  id: string;
  sender: "user" | "bot" | string;
  message: string;
  user_id: string | null;
  created_at: string; // ISO from DB
};

// Local message that may be optimistic/pending
export type LocalMessage = ChatMessageDB & { pending?: boolean; tempId?: string };
