// DELETE /me (API.md §2): POST /delete-account (no body) -> 204
// Requires the user's JWT. With the service role:
//   1. removes every Storage object under `<uid>/` in every bucket (avatars, post-images, and any
//      bucket added later), listing recursively and page by page;
//   2. calls auth.admin.deleteUser(uid). GoTrue deletes the auth.users row, which cascades to
//      public.profiles; the Store's BEFORE DELETE trigger on profiles
//      (private.store_before_profile_delete, migration 20261120001110) settles orders, refunds and
//      redacts addresses in that same transaction, then the other cascades run. This is the same
//      deletion public.delete_my_account() performs; that RPC is no longer client-callable
//      (migration 20261120002010) because it cannot remove Storage files;
//   3. sweeps Storage once more (best effort) for uploads that raced the deletion, since the
//      caller's access token stays valid until it expires.
// Errors use { error: true, code, reason }: 401 no / expired session, 500 Storage or Auth failure
// (nothing is deleted from Auth if the file removal fails, so the call can simply be retried).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, serve } from "../_shared/http.ts";
import { adminClient, requireUser } from "../_shared/supabase.ts";

const PAGE_SIZE = 100;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Every object path under `<prefix>/` in `bucket`. Folders come back with `id === null`. */
async function listObjects(bucket: string, prefix: string): Promise<string[]> {
  const storage = adminClient().storage.from(bucket);
  const files: string[] = [];
  const folders = [prefix];
  while (folders.length > 0) {
    const folder = folders.pop()!;
    for (let offset = 0; ; offset += PAGE_SIZE) {
      const { data, error } = await storage.list(folder, {
        limit: PAGE_SIZE,
        offset,
        sortBy: { column: "name", order: "asc" },
      });
      if (error) {
        console.error(`Listing ${bucket}/${folder} failed`, error);
        throw new ApiError("internal", "Could not delete your files. Try again.");
      }
      for (const entry of data ?? []) {
        const path = `${folder}/${entry.name}`;
        if (entry.id === null) folders.push(path);
        else files.push(path);
      }
      if (!data || data.length < PAGE_SIZE) break;
    }
  }
  return files;
}

/** Removes everything the user owns in Storage; returns how many objects were removed. */
async function removeUserObjects(uid: string): Promise<number> {
  const { data: buckets, error } = await adminClient().storage.listBuckets();
  if (error) {
    console.error("Listing buckets failed", error);
    throw new ApiError("internal", "Could not delete your files. Try again.");
  }
  let removed = 0;
  for (const bucket of buckets ?? []) {
    const paths = await listObjects(bucket.id, uid);
    for (let i = 0; i < paths.length; i += PAGE_SIZE) {
      const chunk = paths.slice(i, i + PAGE_SIZE);
      const { error: removeError } = await adminClient().storage.from(bucket.id).remove(chunk);
      if (removeError) {
        console.error(`Removing objects from ${bucket.id} failed`, removeError);
        throw new ApiError("internal", "Could not delete your files. Try again.");
      }
      removed += chunk.length;
    }
  }
  return removed;
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const { id: uid } = await requireUser(req);
  if (!UUID.test(uid)) throw ApiError.unauthorized("Your session has expired. Sign in again.");

  const removed = await removeUserObjects(uid);

  const { error } = await adminClient().auth.admin.deleteUser(uid);
  if (error) {
    console.error(`Deleting auth user ${uid} failed`, error);
    throw new ApiError("internal", "Could not delete your account. Try again.");
  }

  try {
    const late = await removeUserObjects(uid);
    if (late > 0) console.warn(`Removed ${late} object(s) uploaded during deletion of ${uid}`);
  } catch (sweepError) {
    console.error(`Post-deletion Storage sweep for ${uid} failed; remove <bucket>/${uid}/ by hand`, sweepError);
  }

  console.info(`Deleted account ${uid} (${removed} Storage object(s))`);
  return new Response(null, { status: 204 });
});
