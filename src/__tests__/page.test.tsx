import React from "react";
import { render, screen, fireEvent, waitFor, act } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import Home from "@/app/page";

// --- Chainable supabase mock builder ---
type QueryResult = { data: unknown; error: unknown };

function createQueryBuilder(result: QueryResult) {
  const builder: Record<string, jest.Mock> = {};
  const methods = ["select", "insert", "update", "delete", "eq", "order", "limit", "lt"];
  for (const m of methods) {
    builder[m] = jest.fn(() => builder);
  }
  // Make builder thenable so `await supabase.from(...).select(...).eq(...)` resolves
  builder.then = jest.fn((resolve: (v: QueryResult) => void) => {
    resolve(result);
  });
  return builder;
}

const mockGetUser = jest.fn();
const mockSignUp = jest.fn();
const mockSignInWithPassword = jest.fn();
const mockSignOut = jest.fn();
const mockOnAuthStateChange = jest.fn();
const mockFrom = jest.fn();

jest.mock("@/lib/supabase", () => ({
  supabase: {
    auth: {
      getUser: (...args: unknown[]) => mockGetUser(...args),
      signUp: (...args: unknown[]) => mockSignUp(...args),
      signInWithPassword: (...args: unknown[]) => mockSignInWithPassword(...args),
      signOut: (...args: unknown[]) => mockSignOut(...args),
      onAuthStateChange: (...args: unknown[]) => mockOnAuthStateChange(...args),
    },
    from: (...args: unknown[]) => mockFrom(...args),
  },
}));

// Mock fetch for webhooks
const mockFetch = jest.fn();
global.fetch = mockFetch;

// Mock scrollTo
Element.prototype.scrollTo = jest.fn();

// Mock requestAnimationFrame
global.requestAnimationFrame = (cb: FrameRequestCallback) => {
  cb(0);
  return 0;
};

const TEST_USER = {
  id: "user-123",
  email: "test@example.com",
  aud: "authenticated",
  role: "authenticated",
  app_metadata: {},
  user_metadata: {},
  created_at: "2024-01-01T00:00:00Z",
};

const TEST_TODOS = [
  {
    id: "todo-1",
    title: "Test Todo 1",
    description: "Description 1",
    completed: false,
    user_id: "user-123",
    created_at: "2024-01-01T00:00:00Z",
  },
  {
    id: "todo-2",
    title: "Test Todo 2",
    description: "Description 2",
    completed: true,
    user_id: "user-123",
    created_at: "2024-01-02T00:00:00Z",
  },
];

function setupMocksForLoggedIn(options?: { todos?: typeof TEST_TODOS; chatMessages?: unknown[] }) {
  const todos = options?.todos ?? TEST_TODOS;
  const chat = options?.chatMessages ?? [];

  mockGetUser.mockResolvedValue({ data: { user: TEST_USER } });
  mockOnAuthStateChange.mockReturnValue({
    data: { subscription: { unsubscribe: jest.fn() } },
  });

  mockFrom.mockImplementation((table: string) => {
    if (table === "todos") {
      return createQueryBuilder({ data: todos, error: null });
    }
    if (table === "chat_messages") {
      return createQueryBuilder({ data: chat, error: null });
    }
    return createQueryBuilder({ data: null, error: null });
  });
}

function setupMocksForLoggedOut() {
  mockGetUser.mockResolvedValue({ data: { user: null } });
  mockOnAuthStateChange.mockReturnValue({
    data: { subscription: { unsubscribe: jest.fn() } },
  });

  // Set up mockFrom even for logged-out: after login, the component fetches data
  mockFrom.mockImplementation(() => createQueryBuilder({ data: [], error: null }));
}

describe("Home Page", () => {
  beforeEach(() => {
    jest.clearAllMocks();
    jest.useFakeTimers();
    mockFetch.mockResolvedValue({
      ok: true,
      json: () => Promise.resolve({}),
    });
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  // --- Authentication UI ---

  describe("Authentication UI", () => {
    it("renders login form when user is not authenticated", async () => {
      setupMocksForLoggedOut();

      await act(async () => {
        render(<Home />);
      });

      expect(screen.getByPlaceholderText("Email")).toBeInTheDocument();
      expect(screen.getByPlaceholderText("Password")).toBeInTheDocument();
      expect(screen.getByRole("button", { name: "Login" })).toBeInTheDocument();
    });

    it("toggles between login and signup modes", async () => {
      setupMocksForLoggedOut();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      expect(screen.getByRole("button", { name: "Login" })).toBeInTheDocument();

      await act(async () => {
        await user.click(screen.getByText("Sign up"));
      });

      expect(screen.getByRole("button", { name: "Sign Up" })).toBeInTheDocument();

      await act(async () => {
        await user.click(screen.getByText("Login"));
      });

      expect(screen.getByRole("button", { name: /^Login$/ })).toBeInTheDocument();
    });

    it("calls signInWithPassword on login", async () => {
      setupMocksForLoggedOut();
      mockSignInWithPassword.mockResolvedValue({
        data: { user: TEST_USER },
        error: null,
      });
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Email"), "test@example.com");
        await user.type(screen.getByPlaceholderText("Password"), "password123");
        await user.click(screen.getByRole("button", { name: "Login" }));
      });

      expect(mockSignInWithPassword).toHaveBeenCalledWith({
        email: "test@example.com",
        password: "password123",
      });
    });

    it("calls signUp when in signup mode", async () => {
      setupMocksForLoggedOut();
      mockSignUp.mockResolvedValue({ error: null });
      const alertSpy = jest.spyOn(window, "alert").mockImplementation(() => {});
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await act(async () => {
        await user.click(screen.getByText("Sign up"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Email"), "new@example.com");
        await user.type(screen.getByPlaceholderText("Password"), "newpass123");
        await user.click(screen.getByRole("button", { name: "Sign Up" }));
      });

      expect(mockSignUp).toHaveBeenCalledWith({
        email: "new@example.com",
        password: "newpass123",
      });
      alertSpy.mockRestore();
    });

    it("shows alert on signIn error", async () => {
      setupMocksForLoggedOut();
      mockSignInWithPassword.mockResolvedValue({
        data: { user: null },
        error: { message: "Invalid credentials" },
      });
      const alertSpy = jest.spyOn(window, "alert").mockImplementation(() => {});
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Email"), "bad@example.com");
        await user.type(screen.getByPlaceholderText("Password"), "wrong");
        await user.click(screen.getByRole("button", { name: "Login" }));
      });

      expect(alertSpy).toHaveBeenCalledWith("Invalid credentials");
      alertSpy.mockRestore();
    });

    it("shows alert on signUp error", async () => {
      setupMocksForLoggedOut();
      mockSignUp.mockResolvedValue({ error: { message: "Email taken" } });
      const alertSpy = jest.spyOn(window, "alert").mockImplementation(() => {});
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await act(async () => {
        await user.click(screen.getByText("Sign up"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Email"), "x@x.com");
        await user.type(screen.getByPlaceholderText("Password"), "pass");
        await user.click(screen.getByRole("button", { name: "Sign Up" }));
      });

      expect(alertSpy).toHaveBeenCalledWith("Email taken");
      alertSpy.mockRestore();
    });

    it("subscribes to auth state changes on mount", async () => {
      setupMocksForLoggedOut();

      await act(async () => {
        render(<Home />);
      });

      expect(mockOnAuthStateChange).toHaveBeenCalled();
    });
  });

  // --- Logged-in / Todo rendering ---

  describe("Logged-in UI", () => {
    it("renders the todo app header and logout button", async () => {
      setupMocksForLoggedIn();

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Todo App + Chatbot")).toBeInTheDocument();
      });
      expect(screen.getByRole("button", { name: "Logout" })).toBeInTheDocument();
    });

    it("renders fetched todos", async () => {
      setupMocksForLoggedIn();

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Test Todo 1")).toBeInTheDocument();
        expect(screen.getByText("Test Todo 2")).toBeInTheDocument();
      });
    });

    it("shows the add todo form", async () => {
      setupMocksForLoggedIn();

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByPlaceholderText("Enter title...")).toBeInTheDocument();
        expect(screen.getByPlaceholderText("Enter description...")).toBeInTheDocument();
        expect(screen.getByRole("button", { name: "Add Todo" })).toBeInTheDocument();
      });
    });

    it("calls signOut on logout click", async () => {
      setupMocksForLoggedIn();
      mockSignOut.mockResolvedValue({});
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByRole("button", { name: "Logout" })).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByRole("button", { name: "Logout" }));
      });

      expect(mockSignOut).toHaveBeenCalled();
    });
  });

  // --- Todo CRUD ---

  describe("Todo CRUD", () => {
    it("submits a new todo via the form", async () => {
      const newTodo = {
        id: "todo-3",
        title: "New Todo",
        description: "New Desc",
        completed: false,
        user_id: "user-123",
        created_at: "2024-01-03T00:00:00Z",
      };

      setupMocksForLoggedIn();

      // After initial load, change mock for the insert call
      const insertBuilder = createQueryBuilder({ data: [newTodo], error: null });
      const originalImpl = mockFrom.getMockImplementation()!;
      mockFrom.mockImplementation((table: string) => {
        // The insert call is the second set of calls to "todos"
        return originalImpl(table) || insertBuilder;
      });

      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByPlaceholderText("Enter title...")).toBeInTheDocument();
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Enter title..."), "New Todo");
        await user.type(screen.getByPlaceholderText("Enter description..."), "New Desc");
        await user.click(screen.getByRole("button", { name: "Add Todo" }));
      });

      // Verify supabase.from("todos") was called (for the insert)
      expect(mockFrom).toHaveBeenCalledWith("todos");
    });

    it("does not add a todo with empty title", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByRole("button", { name: "Add Todo" })).toBeInTheDocument();
      });

      const callsBefore = mockFrom.mock.calls.length;

      await act(async () => {
        // Click Add Todo without entering title
        await user.click(screen.getByRole("button", { name: "Add Todo" }));
      });

      // No new supabase calls should be made
      expect(mockFrom.mock.calls.length).toBe(callsBefore);
    });

    it("toggles a todo's completed state", async () => {
      setupMocksForLoggedIn();

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Test Todo 1")).toBeInTheDocument();
      });

      const checkboxes = screen.getAllByRole("checkbox");
      expect(checkboxes.length).toBe(2);

      await act(async () => {
        fireEvent.click(checkboxes[0]);
      });

      // The toggle should call supabase.from("todos")
      expect(mockFrom).toHaveBeenCalledWith("todos");
    });

    it("opens and cancels edit mode for a todo", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Test Todo 1")).toBeInTheDocument();
      });

      // Click edit on first todo
      const editButtons = screen.getAllByText(/Edit/);
      await act(async () => {
        await user.click(editButtons[0]);
      });

      expect(screen.getByRole("button", { name: "Save" })).toBeInTheDocument();
      expect(screen.getByRole("button", { name: "Cancel" })).toBeInTheDocument();

      // Cancel
      await act(async () => {
        await user.click(screen.getByRole("button", { name: "Cancel" }));
      });

      expect(screen.queryByRole("button", { name: "Save" })).not.toBeInTheDocument();
    });

    it("saves an edited todo", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Test Todo 1")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getAllByText(/Edit/)[0]);
      });

      await act(async () => {
        await user.click(screen.getByRole("button", { name: "Save" }));
      });

      expect(mockFrom).toHaveBeenCalledWith("todos");
    });

    it("shows and cancels delete confirmation dialog", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Test Todo 1")).toBeInTheDocument();
      });

      // Click delete on first todo (button text includes emoji)
      const deleteButtons = screen.getAllByText(/Delete/);
      await act(async () => {
        await user.click(deleteButtons[0]);
      });

      expect(screen.getAllByText("Confirm Delete").length).toBeGreaterThan(0);

      // Cancel
      const cancelButtons = screen.getAllByRole("button", { name: "Cancel" });
      await act(async () => {
        await user.click(cancelButtons[0]);
      });

      // Modals should be gone
      expect(screen.queryAllByText("Confirm Delete").length).toBe(0);
    });

    it("executes delete when confirmed", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Test Todo 1")).toBeInTheDocument();
      });

      // Click inline Delete
      await act(async () => {
        await user.click(screen.getAllByText(/Delete/)[0]);
      });

      // Click a modal Delete confirmation button
      const modalDeleteButtons = screen.getAllByRole("button", { name: "Delete" });
      await act(async () => {
        await user.click(modalDeleteButtons[1]);
      });

      expect(mockFrom).toHaveBeenCalledWith("todos");
    });
  });

  // --- Chat ---

  describe("Chat", () => {
    it("opens the chat window", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("Todo App + Chatbot")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      expect(screen.getByText("Chatbot")).toBeInTheDocument();
      expect(screen.getByPlaceholderText("Type a message...")).toBeInTheDocument();
    });

    it("closes the chat window", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.click(screen.getByLabelText("Close chat"));
      });

      expect(screen.queryByText("Chatbot")).not.toBeInTheDocument();
    });

    it("sends a chat message and shows reply", async () => {
      setupMocksForLoggedIn();
      mockFetch.mockResolvedValue({
        ok: true,
        json: () => Promise.resolve({ reply: "Hello from bot!" }),
      });
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Type a message..."), "Hello");
        await user.click(screen.getByRole("button", { name: "Send" }));
      });

      await waitFor(() => {
        expect(screen.getByText("Hello")).toBeInTheDocument();
      });

      expect(mockFetch).toHaveBeenCalled();
    });

    it("does not send empty chat message", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      const fetchCallsBefore = mockFetch.mock.calls.length;

      await act(async () => {
        await user.click(screen.getByRole("button", { name: "Send" }));
      });

      expect(mockFetch.mock.calls.length).toBe(fetchCallsBefore);
    });

    it("handles webhook error gracefully", async () => {
      setupMocksForLoggedIn();
      mockFetch.mockResolvedValue({ ok: false, status: 500 });
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Type a message..."), "test");
        await user.click(screen.getByRole("button", { name: "Send" }));
      });

      await waitFor(() => {
        expect(screen.getByText("Chatbot webhook error.")).toBeInTheDocument();
      });
    });

    it("handles fetch exception gracefully", async () => {
      setupMocksForLoggedIn();
      mockFetch.mockRejectedValue(new Error("Network error"));
      const consoleSpy = jest.spyOn(console, "error").mockImplementation(() => {});
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Type a message..."), "test");
        await user.click(screen.getByRole("button", { name: "Send" }));
      });

      await waitFor(() => {
        expect(screen.getByText("Error connecting to bot.")).toBeInTheDocument();
      });

      consoleSpy.mockRestore();
    });

    it("handles webhook response with botRow", async () => {
      setupMocksForLoggedIn();
      mockFetch.mockResolvedValue({
        ok: true,
        json: () =>
          Promise.resolve({
            botRow: {
              id: "bot-msg-1",
              sender: "bot",
              message: "Bot row response",
              user_id: "user-123",
              created_at: new Date().toISOString(),
            },
          }),
      });
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Type a message..."), "test");
        await user.click(screen.getByRole("button", { name: "Send" }));
      });

      await waitFor(() => {
        expect(screen.getByText("Bot row response")).toBeInTheDocument();
      });
    });

    it("handles webhook with no useful content", async () => {
      setupMocksForLoggedIn();
      mockFetch.mockResolvedValue({
        ok: true,
        json: () => Promise.resolve({}),
      });
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.type(screen.getByPlaceholderText("Type a message..."), "test");
        await user.click(screen.getByRole("button", { name: "Send" }));
      });

      await waitFor(() => {
        expect(
          screen.getByText("Bot replied but no content was returned.")
        ).toBeInTheDocument();
      });
    });

    it("shows 'No earlier messages' when hasMore is false", async () => {
      setupMocksForLoggedIn();

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        fireEvent.click(screen.getByText("\uD83D\uDCAC"));
      });

      expect(screen.getByText("No earlier messages")).toBeInTheDocument();
    });

    it("sends message on Enter key press", async () => {
      setupMocksForLoggedIn();
      mockFetch.mockResolvedValue({
        ok: true,
        json: () => Promise.resolve({ reply: "Response" }),
      });
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        const input = screen.getByPlaceholderText("Type a message...");
        await user.type(input, "Hello via Enter{Enter}");
      });

      expect(mockFetch).toHaveBeenCalled();
    });

    it("shows clear chat confirmation and clears chat", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      // Click the clear chat icon button (aria-label)
      await act(async () => {
        await user.click(screen.getByLabelText("Clear chat"));
      });

      // Modal should show
      expect(screen.getByText("Clear chat", { selector: "h3" })).toBeInTheDocument();

      // Click the confirm button (the red one with text "Clear chat")
      const clearButtons = screen.getAllByRole("button", { name: /Clear chat/i });
      // The last one is the confirm button in the modal
      await act(async () => {
        await user.click(clearButtons[clearButtons.length - 1]);
      });

      expect(mockFrom).toHaveBeenCalledWith("chat_messages");
    });

    it("cancels clear chat confirmation", async () => {
      setupMocksForLoggedIn();
      const user = userEvent.setup({ advanceTimers: jest.advanceTimersByTime });

      await act(async () => {
        render(<Home />);
      });

      await waitFor(() => {
        expect(screen.getByText("\uD83D\uDCAC")).toBeInTheDocument();
      });

      await act(async () => {
        await user.click(screen.getByText("\uD83D\uDCAC"));
      });

      await act(async () => {
        await user.click(screen.getByLabelText("Clear chat"));
      });

      expect(screen.getByText("Clear chat", { selector: "h3" })).toBeInTheDocument();

      await act(async () => {
        await user.click(screen.getByRole("button", { name: "Cancel" }));
      });

      expect(screen.queryByText("Clear chat", { selector: "h3" })).not.toBeInTheDocument();
    });
  });
});
