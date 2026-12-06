/** Small pseudo-3D toolkit: CSS boxes, perspective floor, tilted stages, extruded type. */
import React from "react";
import { AbsoluteFill } from "remotion";
import { C } from "./ui";

export const shade = (col: string) => (col === C.red ? "#3B0A16" : col === GOLD ? "#5A4416" : "#0B3236");
export const GOLD = "#E2C275";

/** Stacked shadows that read as an extruded slab of type. */
export const extrude = (col: string, depth = 12) => {
  const s = shade(col);
  const layers: string[] = [];
  for (let i = 1; i <= depth; i++) layers.push(`${i * 0.7}px ${i}px 0 ${s}`);
  layers.push(`${depth}px ${depth + 6}px 24px rgba(0,0,0,0.6)`);
  return layers.join(", ");
};

/** Perspective grid floor receding to a glowing horizon. */
export const Floor3D: React.FC<{ col?: string; t: number; speed?: number; top?: number; opacity?: number }> = ({
  col = C.teal,
  t,
  speed = 120,
  top = 640,
  opacity = 0.4,
}) => (
  <>
    <div
      style={{
        position: "absolute",
        left: -1200,
        right: -1200,
        top,
        height: 1600,
        transform: "perspective(700px) rotateX(74deg)",
        transformOrigin: "50% 0%",
        backgroundImage: `linear-gradient(${col}66 2px, transparent 2px), linear-gradient(90deg, ${col}66 2px, transparent 2px)`,
        backgroundSize: "140px 140px",
        backgroundPosition: `0px ${t * speed}px`,
        maskImage: "linear-gradient(to bottom, transparent 0%, black 25%, black 60%, transparent 100%)",
        WebkitMaskImage: "linear-gradient(to bottom, transparent 0%, black 25%, black 60%, transparent 100%)",
        opacity,
      }}
    />
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: top - 2,
        height: 2,
        background: `linear-gradient(90deg, transparent, ${col}, transparent)`,
        boxShadow: `0 0 40px 6px ${col}44`,
        opacity: opacity * 1.2,
      }}
    />
  </>
);

/** A perspective stage whose content is a tilted plane; tilt is in degrees. */
export const Tilt: React.FC<{ rx: number; ry: number; z?: number; children: React.ReactNode; persp?: number; origin?: string }> = ({
  rx,
  ry,
  z = 0,
  children,
  persp = 1800,
  origin = "50% 45%",
}) => (
  <AbsoluteFill style={{ perspective: `${persp}px`, perspectiveOrigin: origin }}>
    <AbsoluteFill style={{ transformStyle: "preserve-3d", transform: `translateZ(${z}px) rotateX(${rx}deg) rotateY(${ry}deg)` }}>
      {children}
    </AbsoluteFill>
  </AbsoluteFill>
);

/** A true CSS box: front, sides and top faces, anchored at its bottom edge. */
export const Box3D: React.FC<{ w: number; h: number; d: number; col: string; glow?: boolean; hatch?: boolean; label?: React.ReactNode }> = ({
  w,
  h,
  d,
  col,
  glow,
  hatch,
  label,
}) => {
  const face: React.CSSProperties = { position: "absolute", backfaceVisibility: "hidden" };
  const fill = hatch ? `repeating-linear-gradient(45deg, ${col}cc 0 10px, transparent 10px 20px)` : undefined;
  return (
    <div style={{ position: "relative", width: w, height: h, transformStyle: "preserve-3d" }}>
      <div
        style={{
          ...face,
          left: 0,
          top: 0,
          width: w,
          height: h,
          transform: `translateZ(${d / 2}px)`,
          background: fill ?? `linear-gradient(180deg, ${col}, ${col}cc)`,
          boxShadow: glow ? `0 0 40px ${col}` : "none",
          border: hatch ? `2px dashed ${col}` : "none",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
        }}
      >
        {label}
      </div>
      <div style={{ ...face, left: (w - d) / 2, top: 0, width: d, height: h, transform: `rotateY(90deg) translateZ(${w / 2}px)`, background: fill ?? shade(col) }} />
      <div style={{ ...face, left: (w - d) / 2, top: 0, width: d, height: h, transform: `rotateY(-90deg) translateZ(${w / 2}px)`, background: fill ?? shade(col) }} />
      <div
        style={{
          ...face,
          left: 0,
          top: (h - d) / 2,
          width: w,
          height: d,
          transform: `rotateX(90deg) translateZ(${h / 2}px)`,
          background: hatch ? "transparent" : col,
          filter: "brightness(1.45)",
        }}
      />
    </div>
  );
};

/** A tilted glass panel with a visible slab edge. */
export const Glass: React.FC<{ col?: string; style?: React.CSSProperties; children?: React.ReactNode }> = ({ col = C.teal, style, children }) => (
  <div
    style={{
      position: "absolute",
      background: "rgba(12,18,28,0.82)",
      border: `1px solid ${col}55`,
      boxShadow: `14px 16px 0 ${shade(col)}, 0 40px 80px rgba(0,0,0,0.55)`,
      transformStyle: "preserve-3d",
      ...style,
    }}
  >
    {children}
  </div>
);
