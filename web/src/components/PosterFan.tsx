import { posterUrl } from "@/lib/media";

/** PosterFan / CoverStack: peek 20, shrink 0.09, max 5. */
export function PosterFan({
  paths,
  title,
  mainWidth = 80,
  mirrored = false,
  glow = false,
}: {
  paths: (string | null | undefined)[];
  title: string;
  mainWidth?: number;
  mirrored?: boolean;
  glow?: boolean;
}) {
  const list = paths.filter(Boolean).slice(0, 5) as string[];
  const peek = 20;
  const shrink = 0.09;
  const totalWidth = mainWidth + peek * Math.max(list.length - 1, 0);
  const mainHeight = mainWidth * 1.5;

  if (list.length === 0) {
    return (
      <div
        className="grid place-items-center rounded-[12px] bg-[var(--bg-secondary)] text-sm font-bold text-[var(--secondary)]"
        style={{ width: mainWidth, height: mainHeight }}
      >
        {title.slice(0, 1).toUpperCase()}
      </div>
    );
  }

  return (
    <div
      className="relative shrink-0"
      style={{
        width: totalWidth,
        height: mainHeight,
        filter: glow ? "drop-shadow(0 8px 18px rgba(0,0,0,0.28))" : undefined,
      }}
    >
      {list.map((path, i) => {
        const scale = 1 - i * shrink;
        const w = mainWidth * scale;
        const h = mainHeight * scale;
        const offset = i * peek;
        const src = posterUrl(path, "w185");
        const style: React.CSSProperties = mirrored
          ? { width: w, height: h, right: offset, bottom: 0, zIndex: list.length - i }
          : { width: w, height: h, left: offset, bottom: 0, zIndex: list.length - i };
        return (
          <div
            key={`${path}-${i}`}
            className="absolute overflow-hidden rounded-[12px] shadow-[0_6px_14px_rgba(0,0,0,0.22)]"
            style={style}
          >
            {src ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={src} alt="" className="h-full w-full object-cover" />
            ) : (
              <div className="h-full w-full bg-black/15" />
            )}
          </div>
        );
      })}
    </div>
  );
}
