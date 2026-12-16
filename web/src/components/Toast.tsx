"use client";

import { useEffect, useState } from "react";

type ToastPayload = {
  message: string;
  actionLabel?: string;
  onAction?: () => void;
};

let pushToast: ((payload: ToastPayload) => void) | null = null;

export function toast(message: string, options?: { actionLabel?: string; onAction?: () => void }) {
  pushToast?.({
    message,
    actionLabel: options?.actionLabel,
    onAction: options?.onAction,
  });
}

export function ToastHost() {
  const [payload, setPayload] = useState<ToastPayload | null>(null);

  useEffect(() => {
    pushToast = (next) => {
      setPayload(next);
    };
    return () => {
      pushToast = null;
    };
  }, []);

  useEffect(() => {
    if (!payload) return;
    const id = window.setTimeout(() => setPayload(null), payload.actionLabel ? 4000 : 2000);
    return () => window.clearTimeout(id);
  }, [payload]);

  if (!payload) return null;

  return (
    <div className="toast-host" role="status">
      <div className="toast toast-with-action">
        <span>{payload.message}</span>
        {payload.actionLabel && payload.onAction ? (
          <button
            type="button"
            className="toast-action"
            onClick={() => {
              payload.onAction?.();
              setPayload(null);
            }}
          >
            {payload.actionLabel}
          </button>
        ) : null}
      </div>
    </div>
  );
}
