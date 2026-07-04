jest.mock("@supabase/supabase-js", () => ({
  createClient: jest.fn(() => ({ from: jest.fn(), auth: {} })),
}));

describe("supabase client", () => {
  const originalEnv = process.env;

  beforeEach(() => {
    jest.resetModules();
    process.env = {
      ...originalEnv,
      NEXT_PUBLIC_SUPABASE_URL: "https://test.supabase.co",
      NEXT_PUBLIC_SUPABASE_ANON_KEY: "test-anon-key",
    };
  });

  afterEach(() => {
    process.env = originalEnv;
  });

  it("creates a client with the correct URL and anon key", () => {
    require("@/lib/supabase");
    // Get mock reference from the same module instance
    const { createClient } = require("@supabase/supabase-js");
    expect(createClient).toHaveBeenCalledWith(
      "https://test.supabase.co",
      "test-anon-key"
    );
  });

  it("exports the supabase client", () => {
    const mod = require("@/lib/supabase");
    expect(mod.supabase).toBeDefined();
  });
});
