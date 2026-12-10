export default function AppLoading() {
  return (
    <div className="shell space-y-4 py-8" aria-busy="true" aria-label="Loading">
      <div className="skeleton-pulse h-8 w-40" />
      <div className="skeleton-pulse h-[210px] w-full rounded-[20px]" />
      <div className="grid grid-cols-3 gap-3 md:grid-cols-6">
        {Array.from({ length: 6 }).map((_, i) => (
          <div key={i} className="skeleton-pulse aspect-[2/3] w-full" />
        ))}
      </div>
    </div>
  );
}
