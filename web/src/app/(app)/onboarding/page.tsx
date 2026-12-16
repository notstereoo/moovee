import { OnboardingPanel } from "@/components/OnboardingPanel";

export default async function OnboardingPage({
  searchParams,
}: {
  searchParams: Promise<{ edit?: string }>;
}) {
  const params = await searchParams;
  return <OnboardingPanel editing={params.edit === "1"} />;
}
