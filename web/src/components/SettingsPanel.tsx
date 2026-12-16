"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useState } from "react";
import { DEMO_MODE } from "@/lib/demo";
import { clearSessionLocalStorage } from "@/lib/sessionLocal";
import { deleteAccount, signOut } from "@/lib/settings";
import { createClient } from "@/lib/supabase/client";
import { toast } from "./Toast";

export function SettingsPanel() {
  const router = useRouter();
  const [email, setEmail] = useState<string | null>(null);
  const [confirmLogout, setConfirmLogout] = useState(false);
  const [deleteOpen, setDeleteOpen] = useState(false);
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (DEMO_MODE) return;
    const supabase = createClient();
    void supabase.auth.getSession().then(({ data }) => {
      setEmail(data.session?.user.email ?? null);
    });
  }, []);

  function leave() {
    clearSessionLocalStorage();
    router.replace("/login");
    router.refresh();
  }

  async function onLogout() {
    if (DEMO_MODE) {
      toast("Preview only — configure Supabase to switch accounts");
      return;
    }
    setBusy(true);
    try {
      await signOut(createClient());
      leave();
    } catch (err) {
      toast(err instanceof Error ? err.message : "Could not log out");
      setBusy(false);
    }
  }

  async function onDelete(e: FormEvent) {
    e.preventDefault();
    if (DEMO_MODE) {
      toast("Preview only");
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await deleteAccount(createClient(), password);
      leave();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not delete account");
      setBusy(false);
    }
  }

  return (
    <div className="shell settings-page">
      <h1 className="page-title">Settings</h1>
      {email ? <p className="settings-note">Signed in as {email}</p> : null}

      <section className="settings-block">
        <h2 className="title3">Privacy</h2>
        <p className="settings-note">
          Private profile, display name, bio, and banner are changed in the profile editor.
        </p>
        <Link href="/profile?edit=1" className="sheet-link">
          Edit profile
        </Link>
      </section>

      <section className="settings-block">
        <h2 className="title3">Recommendations</h2>
        <p className="settings-note">Favorite movies and actors shape Picks for You and related rows.</p>
        <Link href="/onboarding?edit=1" className="sheet-link">
          Favorite movies and actors
        </Link>
      </section>

      <section className="settings-block">
        <h2 className="title3">Account</h2>
        {confirmLogout ? (
          <div className="settings-confirm">
            <p className="settings-note">Log out of your account?</p>
            <div className="settings-confirm-actions">
              <button type="button" className="settings-btn" onClick={() => setConfirmLogout(false)} disabled={busy}>
                Cancel
              </button>
              <button type="button" className="settings-btn is-danger" onClick={() => void onLogout()} disabled={busy}>
                {busy ? "Logging out…" : "Log out"}
              </button>
            </div>
          </div>
        ) : (
          <button type="button" className="settings-btn is-danger" onClick={() => setConfirmLogout(true)}>
            Log out
          </button>
        )}
        <button
          type="button"
          className="settings-btn is-danger"
          onClick={() => {
            setError(null);
            setPassword("");
            setDeleteOpen(true);
          }}
        >
          Delete account
        </button>
      </section>

      {deleteOpen ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Delete account">
          <button
            type="button"
            className="sheet-backdrop"
            aria-label="Close"
            onClick={() => {
              if (!busy) setDeleteOpen(false);
            }}
          />
          <form className="sheet-panel" onSubmit={(e) => void onDelete(e)}>
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <div>
                <h3 className="save-sheet-title">Delete account</h3>
                <p className="settings-note">
                  This permanently deletes your account, collections, and reviews. Enter your password to confirm.
                </p>
              </div>
              <button type="button" className="sheet-done" onClick={() => setDeleteOpen(false)} disabled={busy}>
                Cancel
              </button>
            </div>
            <div className="settings-delete-body">
              <input
                type="password"
                className="field"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="Password"
                autoComplete="current-password"
                aria-label="Password"
              />
              {error ? <p className="create-error">{error}</p> : null}
              <button
                type="submit"
                className="btn-create-submit settings-delete-submit"
                disabled={busy || password.length < 1}
              >
                {busy ? "Deleting…" : "Delete account"}
              </button>
            </div>
          </form>
        </div>
      ) : null}
    </div>
  );
}
