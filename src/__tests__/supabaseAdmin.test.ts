jest.mock("@supabase/supabase-js", () => ({
  createClient: jest.fn(() => ({ from: jest.fn(), auth: {} })),
}));

describe("supabaseAdmin client", () => {
  const originalEnv = process.env;

  beforeEach(() => {
    jest.resetModules();
    process.env = { ...originalEnv };
  });

  afterEach(() => {
    process.env = originalEnv;
  });

  it("creates an admin client with URL and service role key", () => {
    process.env.NEXT_PUBLIC_SUPABASE_URL = "https://test.supabase.co";
    process.env.SUPABASE_SERVICE_ROLE_KEY = "test-service-key";

    require("@/lib/supabaseAdmin");
    const { createClient } = require("@supabase/supabase-js");
    expect(createClient).toHaveBeenCalledWith(
      "https://test.supabase.co",
      "test-service-key"
    );
  });

  it("exports the supabaseAdmin client", () => {
    process.env.NEXT_PUBLIC_SUPABASE_URL = "https://test.supabase.co";
    process.env.SUPABASE_SERVICE_ROLE_KEY = "test-service-key";

    const mod = require("@/lib/supabaseAdmin");
    expect(mod.supabaseAdmin).toBeDefined();
  });

  it("throws if NEXT_PUBLIC_SUPABASE_URL is missing", () => {
    delete process.env.NEXT_PUBLIC_SUPABASE_URL;
    process.env.SUPABASE_SERVICE_ROLE_KEY = "test-service-key";

    expect(() => require("@/lib/supabaseAdmin")).toThrow(
      "Missing Supabase environment variables"
    );
  });

  it("throws if SUPABASE_SERVICE_ROLE_KEY is missing", () => {
    process.env.NEXT_PUBLIC_SUPABASE_URL = "https://test.supabase.co";
    delete process.env.SUPABASE_SERVICE_ROLE_KEY;

    expect(() => require("@/lib/supabaseAdmin")).toThrow(
      "Missing Supabase environment variables"
    );
  });
});
