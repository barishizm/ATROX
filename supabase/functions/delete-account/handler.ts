import { authenticate, json, USER_TABLES, type UserDataStore } from "../_shared/user-data.ts";

export interface DeleteDeps {
  store: UserDataStore;
  /** Revokes the user's Sign in with Apple tokens; nil when Apple is not configured. */
  revokeApple?: (authorizationCode: string) => Promise<void>;
  /** When set, the token's last interactive sign-in must be at most this old (seconds); else 401 `reauth_required`. */
  maxSignInAgeSeconds?: number;
  now?: () => number;
}

export const DELETES_PER_HOUR = 5;

/**
 * delete-account (P045): revoke Apple tokens (when the app sends a fresh authorization code), delete the user's uploaded photos and every row of
 * the user — children first — and finally the Auth user. Body: `{ "apple_authorization_code"?: string }`.
 * A failed Apple revocation does not keep the account alive; it is reported as `apple_revoked: false`.
 */
export function createDeleteHandler({ store, revokeApple, maxSignInAgeSeconds, now }: DeleteDeps) {
  return async (request: Request): Promise<Response> => {
    const userId = await authenticate(request, store, {
      action: "delete_account", limit: DELETES_PER_HOUR, windowSeconds: 3600, maxSignInAgeSeconds, now,
    });
    if (userId instanceof Response) return userId;

    let code: string | undefined;
    const text = await request.text();
    if (text.trim()) {
      let body: unknown;
      try {
        body = JSON.parse(text);
      } catch {
        return json({ error: "invalid_body" }, 400);
      }
      const value = (body as Record<string, unknown> | null)?.apple_authorization_code;
      if (value !== undefined && (typeof value !== "string" || value.length === 0 || value.length > 2048)) {
        return json({ error: "invalid_body" }, 400);
      }
      code = value as string | undefined;
    }

    try {
      // Files first: a failure here leaves the account intact so the user can simply try again.
      await store.deleteFiles(userId);
      for (const table of [...USER_TABLES].reverse()) await store.deleteRows(table, userId);
      await store.deleteAuthUser(userId);
    } catch (error) {
      console.error("delete-account failed", error instanceof Error ? error.message : error);
      return json({ error: "delete_failed" }, 500);
    }
    // Revoke last: a failed deletion must not leave an account whose Apple link is already gone.
    let appleRevoked: boolean | null = null;
    if (code && revokeApple) {
      try {
        await revokeApple(code);
        appleRevoked = true;
      } catch (error) {
        console.error("apple revoke failed", error instanceof Error ? error.message : error);
        appleRevoked = false;
      }
    }

    return json({ deleted: true, apple_revoked: appleRevoked });
  };
}
