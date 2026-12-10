"use client";

import { useEffect, useState } from "react";

let pushToast: ((message: string) => void) | null = null;

export function toast(message: string) {
  pushToast?.(message);
}

export function ToastHost() {
  const [message, setMessage] = useState<string | null>(null);

  useEffect(() => {
    pushToast = (next) => {
      setMessage(next);
    };
    return () => {
      pushToast = null;
    };
  }, []);

  useEffect(() => {
    if (!message) return;
    const id = window.setTimeout(() => setMessage(null), 2000);
    return () => window.clearTimeout(id);
  }, [message]);

  if (!message) return null;

  return (
    <div className="toast-host" role="status">
      <div className="toast">{message}</div>
    </div>
  );
}
