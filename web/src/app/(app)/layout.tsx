import { AppChrome } from "@/components/AppChrome";
import { OnboardingGate } from "@/components/OnboardingGate";
import { DEMO_MODE } from "@/lib/demo";

/**
 * Layout без сетевых вызовов: auth уже в middleware (getSession),
 * username подтягивает AppChrome на клиенте.
 * Раньше тут getUser + ensureSystemCollections + profiles на каждый переход.
 */
export default function AppLayout({ children }: { children: React.ReactNode }) {
  return (
    <div className="app-frame min-h-screen">
      <AppChrome demo={DEMO_MODE} />
      <OnboardingGate />
      {children}
    </div>
  );
}
