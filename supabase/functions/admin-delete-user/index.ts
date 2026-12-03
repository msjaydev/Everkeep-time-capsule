import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const jsonHeaders = { ...cors, "Content-Type": "application/json" };
const PAGE_SIZE = 100;
const REMOVE_BATCH_SIZE = 100;

/**
 * Collect every object below a user's UUID folder, including nested folders.
 * Storage listing is paginated; any listing/removal error aborts account deletion
 * so we never knowingly leave a partially cleaned account behind.
 */
async function listUserMediaFiles(storage: any, userId: string) {
  const paths: string[] = [];

  async function walk(folder: string): Promise<void> {
    for (let offset = 0; ; offset += PAGE_SIZE) {
      const { data, error } = await storage.list(folder, {
        limit: PAGE_SIZE,
        offset,
        sortBy: { column: "name", order: "asc" },
      });
      if (error) throw new Error(`Could not list user media: ${error.message}`);
      if (!data) throw new Error("Could not read user media listing");

      for (const entry of data) {
        if (typeof entry.name !== "string" || !entry.name || entry.name === "." ||
            entry.name === ".." || entry.name.includes("/") || entry.name.includes(String.fromCharCode(92))) {
          throw new Error("Unexpected entry in user media folder; account deletion was stopped");
        }
        const path = `${folder}/${entry.name}`;
        // Supabase Storage represents folders with a null id and null metadata.
        if (entry.id == null && entry.metadata == null) {
          await walk(path);
        } else {
          paths.push(path);
        }
      }

      if (data.length < PAGE_SIZE) break;
    }
  }

  await walk(userId);
  return paths;
}

async function removeUserMedia(storage: any, userId: string) {
  const paths = await listUserMediaFiles(storage, userId);
  for (let i = 0; i < paths.length; i += REMOVE_BATCH_SIZE) {
    const { error } = await storage.remove(paths.slice(i, i + REMOVE_BATCH_SIZE));
    if (error) throw new Error(`Could not remove user media: ${error.message}`);
  }
  return paths.length;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), { status: 405, headers: jsonHeaders });
  }

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) throw new Error("Sign-in required");

    const callerClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });
    const { data: { user: caller }, error: authError } = await callerClient.auth.getUser();
    if (authError || !caller) throw new Error("Invalid session");

    const { data: callerProfile, error: profileError } = await callerClient
      .from("profiles").select("role").eq("id", caller.id).single();
    if (profileError || callerProfile?.role !== "admin") {
      throw new Error("Administrator access required");
    }

    const body = await req.json();
    const targetId = body?.user_id;
    if (typeof targetId !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(targetId)) {
      throw new Error("A valid user ID is required");
    }
    if (targetId === caller.id) throw new Error("You cannot delete your own administrator account");

    const adminClient = createClient(url, serviceKey, { auth: { persistSession: false } });
    const { data: targetProfile, error: targetError } = await adminClient
      .from("profiles").select("role").eq("id", targetId).maybeSingle();
    if (targetError) throw targetError;
    if (!targetProfile) throw new Error("User not found");

    if (targetProfile.role === "admin") {
      const { count, error } = await adminClient
        .from("profiles").select("id", { count: "exact", head: true }).eq("role", "admin");
      if (error) throw error;
      if ((count ?? 0) <= 1) throw new Error("The last administrator cannot be deleted");
    }

    // Remove storage objects before deleting the Auth user. If cleanup fails,
    // keep the account intact so an administrator can retry safely.
    const removedMediaFiles = await removeUserMedia(
      adminClient.storage.from("capsule-media"),
      targetId,
    );

    const { error: deleteError } = await adminClient.auth.admin.deleteUser(targetId);
    if (deleteError) {
      throw new Error(`Media was removed, but the account could not be deleted: ${deleteError.message}`);
    }

    return new Response(JSON.stringify({ success: true, removed_media_files: removedMediaFiles }), {
      status: 200,
      headers: jsonHeaders,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Request failed";
    const status = message.includes("Administrator access") ? 403
      : message.includes("session") || message.includes("Sign-in") ? 401
      : 400;
    return new Response(JSON.stringify({ error: message }), { status, headers: jsonHeaders });
  }
});
