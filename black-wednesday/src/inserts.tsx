/**
 * Beat-locked cutaways: clean, pseudo-3D market-data cards that fill the two beats before a
 * downbeat, then hand the picture back to the main shot exactly on the bar line.
 */
import React from "react";
import { AbsoluteFill } from "remotion";
import { BEAT, INSERT_BARS, insertStart, rateAt, usdDemAt } from "./data";
import { useGlobal } from "./deco";
import { C, CN, MONO, fmtInt, ip, rnd } from "./ui";
import { Box3D, extrude, shade } from "./three";

const LEN = 2 * BEAT;
const ease = (x: number) => 1 - Math.exp(-Math.max(0, x) * 9);

type Quote = { kind: "quotes"; title: string; date: string; alert?: boolean; noBid?: boolean };
type Big = { kind: "big"; label: string; value: number; prefix?: string; sub: string };
type Steps = { kind: "steps"; title: string; date: string; steps: [string, number | null][]; color?: string };
type Ticket = { kind: "ticket"; header: string; date: string; lines: [string, string][]; stamp: string; color?: string };
type Macro = { kind: "macro"; title: string; date: string; tiles: [string, string, string][] };
type Versus = { kind: "versus"; left: [string, string, string]; right: [string, string, string] };
type Wire = { kind: "wire"; date: string; text: string; sub: string };
type Headline = { kind: "headline"; date: string; head: string; sub: string; tone?: "red" | "teal" };
type Candles = { kind: "candles"; title: string; date: string; from: number; to: number };
type Insert = Quote | Big | Steps | Ticket | Macro | Versus | Wire | Headline | Candles;

const fx = (v: number) => v.toFixed(4);

const DEFS: Record<number, (t0: number) => Insert> = {
  7: () => ({ kind: "quotes", title: "伦敦 · 外汇报价", date: "08 OCT 1990" }),
  10: () => ({ kind: "headline", date: "TUESDAY 9 OCTOBER 1990", head: "STERLING JOINS THE ERM", sub: "英镑加入欧洲汇率机制 · 中心汇率 2.95", tone: "teal" }),
  20: () => ({ kind: "headline", date: "SEPTEMBER 1992", head: "RECESSION DEEPENS — POUND UNDER PRESSURE", sub: "衰退加深 · 英镑承压", tone: "red" }),
  32: (t0) => ({ kind: "candles", title: "英镑兑马克 · 日线", date: "GBP/DEM · 1992", from: 2.93, to: rateAt(t0) }),
  52: () => ({ kind: "headline", date: "WEDNESDAY 16 SEPTEMBER 1992", head: "BANK OF ENGLAND BUYS STERLING", sub: "英格兰银行入场托市", tone: "red" }),
  13: () => ({
    kind: "ticket",
    header: "英格兰银行 · 干预规则",
    date: "ERM · 1990",
    lines: [
      ["ACTION", "BUY GBP / SELL DEM"],
      ["TRIGGER", "GBP/DEM ≤ 2.7780"],
      ["SIZE", "不计代价"],
    ],
    stamp: "MANDATORY",
  }),
  18: () => ({
    kind: "steps",
    title: "德国央行 · 贴现率",
    date: "1990 — 1992",
    steps: [
      ["1990", 6.0],
      ["FEB 91", 6.5],
      ["AUG 91", 7.5],
      ["DEC 91", 8.0],
      ["JUL 92", 8.75],
    ],
  }),
  22: () => ({
    kind: "macro",
    title: "英国 · 1992",
    date: "UNITED KINGDOM",
    tiles: [
      ["基准利率", "10.00%", ""],
      ["失业人数", "≈2.8M", "▲"],
      ["房价", "FALLING", "▼"],
      ["经济", "RECESSION", "▼"],
    ],
  }),
  26: () => ({ kind: "quotes", title: "纽约 · 外汇报价", date: "SEP 1992" }),
  30: () => ({
    kind: "versus",
    left: ["判断错了", "−利差", "最多赔一点息差"],
    right: ["判断对了", "↓↓↓", "英镑自由落体"],
  }),
  34: () => ({ kind: "quotes", title: "伦敦 · 外汇报价", date: "SEP 1992" }),
  38: () => ({ kind: "big", label: "德鲁肯米勒 · 原计划仓位", value: 1_500_000_000, prefix: "$", sub: "SHORT GBP" }),
  42: (t0) => ({
    kind: "ticket",
    header: "量子基金 · 交易单",
    date: "SEP 1992",
    lines: [
      ["ACTION", "SELL GBP / BUY DEM"],
      ["NOTIONAL", "$10,000,000,000"],
      ["RATE", `≈ ${fx(rateAt(t0))}`],
    ],
    stamp: "EXECUTED",
    color: C.red,
  }),
  44: () => ({
    kind: "macro",
    title: "汇率机制 · 裂缝",
    date: "14 SEP 1992",
    tiles: [
      ["意大利里拉", "−7%", "▼"],
      ["德国贴现率", "8.25%", "▼"],
      ["德国伦巴第利率", "9.50%", "▼"],
      ["英镑", "HOLDS", ""],
    ],
  }),
  46: () => ({
    kind: "wire",
    date: "15 SEP 1992",
    text: "SCHLESINGER: ERM TENSIONS NOT OVER",
    sub: "“一些货币，可能需要调整。”",
  }),
  50: () => ({ kind: "quotes", title: "伦敦 · 开盘", date: "16 SEP 1992 · 08:30", alert: true }),
  64: () => ({ kind: "quotes", title: "伦敦 · 抛盘", date: "16 SEP 1992 · LIVE", alert: true, noBid: true }),
  67: () => ({
    kind: "steps",
    title: "英格兰银行 · 基准利率",
    date: "16 SEP 1992",
    steps: [
      ["08:00", 10],
      ["11:00", 12],
      ["14:15", null],
    ],
    color: C.red,
  }),
};

/* ------------------------------------------------------------------ */
/* 3D stage                                                            */
/* ------------------------------------------------------------------ */

const Floor: React.FC<{ col: string; lt: number }> = ({ col, lt }) => (
  <>
    <div
      style={{
        position: "absolute",
        left: -1200,
        right: -1200,
        top: 600,
        height: 1600,
        transform: "perspective(700px) rotateX(74deg)",
        transformOrigin: "50% 0%",
        backgroundImage: `linear-gradient(${col}66 2px, transparent 2px), linear-gradient(90deg, ${col}66 2px, transparent 2px)`,
        backgroundSize: "140px 140px",
        backgroundPosition: `0px ${lt * 520}px`,
        maskImage: "linear-gradient(to bottom, transparent 0%, black 25%, black 60%, transparent 100%)",
        WebkitMaskImage: "linear-gradient(to bottom, transparent 0%, black 25%, black 60%, transparent 100%)",
        opacity: 0.5,
      }}
    />
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: 598,
        height: 2,
        background: `linear-gradient(90deg, transparent, ${col}, transparent)`,
        boxShadow: `0 0 40px 6px ${col}55`,
        opacity: 0.6,
      }}
    />
  </>
);

/** Perspective camera: pushes in from depth, swings to a held angle, kicks on beat 2. */
const Stage: React.FC<{ col: string; lt: number; dir: number; children: React.ReactNode }> = ({ col, lt, dir, children }) => {
  const e = ease(lt * 0.8);
  const b2 = lt - BEAT;
  const kick = b2 >= 0 ? Math.exp(-b2 * 12) : 0;
  const ry = dir * (26 * (1 - e) + 7) + dir * kick * -3;
  const z = -520 * (1 - e) + 60 * kick;
  return (
    <AbsoluteFill style={{ background: C.char, overflow: "hidden" }}>
      <AbsoluteFill style={{ background: `radial-gradient(ellipse at 50% 55%, ${col}22 0%, transparent 60%)` }} />
      <Floor col={col} lt={lt} />
      <AbsoluteFill style={{ perspective: "1700px", perspectiveOrigin: "50% 42%" }}>
        <AbsoluteFill style={{ transformStyle: "preserve-3d", transform: `translateZ(${z}px) rotateX(3deg) rotateY(${ry}deg)` }}>
          {children}
        </AbsoluteFill>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

const Title: React.FC<{ title: string; date: string; col: string; lt: number; left?: number; top?: number }> = ({
  title,
  date,
  col,
  lt,
  left = 230,
  top = 130,
}) => (
  <div style={{ position: "absolute", left, top, transform: "translateZ(90px)" }}>
    <div style={{ fontFamily: MONO, fontSize: 22, letterSpacing: 6, color: col, display: "flex", gap: 14 }}>
      <span style={{ color: C.red, opacity: Math.floor(lt * 8) % 2 ? 0.3 : 1 }}>●</span>
      {date}
    </div>
    <div style={{ fontFamily: CN, fontSize: 46, fontWeight: 900, color: C.white, letterSpacing: 8, marginTop: 6 }}>{title}</div>
  </div>
);

/* ------------------------------------------------------------------ */
/* Card kinds                                                          */
/* ------------------------------------------------------------------ */

const QuoteBoard: React.FC<{ d: Quote; t0: number; lt: number }> = ({ d, t0, lt }) => {
  const base = rateAt(t0);
  const usd = usdDemAt(t0);
  const step = Math.floor(lt * 15);
  const col = d.alert ? C.red : C.teal;
  const b2 = lt - BEAT;
  const rows: [string, number, number][] = [
    ["GBP/DEM", base, -0.0009],
    ["GBP/USD", base / usd, -0.0012],
    ["USD/DEM", usd, 0.0006],
    ["ERM FLOOR", 2.778, 0],
  ];
  const grid = "1.25fr 1fr 1fr 0.4fr";
  return (
    <>
      <Title title={d.title} date={d.date} col={col} lt={lt} />
      <div
        style={{
          position: "absolute",
          left: 230,
          top: 300,
          width: 1380,
          transformStyle: "preserve-3d",
          background: "rgba(12,18,28,0.82)",
          border: `1px solid ${col}55`,
          boxShadow: `16px 18px 0 ${shade(col)}, 0 40px 80px rgba(0,0,0,0.6)`,
          fontFamily: MONO,
        }}
      >
        <div style={{ display: "grid", gridTemplateColumns: grid, fontSize: 20, color: C.dim, letterSpacing: 5, padding: "16px 36px" }}>
          <span>PAIR</span>
          <span>BID</span>
          <span>ASK</span>
          <span />
        </div>
        {rows.map(([pair, v, drift], i) => {
          const e = ease((lt - i * (BEAT / 7)) * 1.6);
          const jitter = drift === 0 ? 0 : (rnd(`${pair}${step}${t0}`) - 0.5) * Math.abs(drift) * 2 + drift * step;
          const bid = v + jitter;
          const hot = i === 0 && b2 >= 0;
          const pop = hot ? 50 * Math.exp(-b2 * 10) + 18 : 0;
          const floor = drift === 0;
          const noBid = d.noBid && i < 2 && step % 2 === 0;
          return (
            <div
              key={pair}
              style={{
                display: "grid",
                gridTemplateColumns: grid,
                alignItems: "center",
                padding: "14px 36px",
                fontSize: 58,
                fontWeight: 700,
                borderTop: `1px solid ${col}2a`,
                opacity: e,
                transform: `translateZ(${6 + 240 * (1 - e) + pop}px)`,
                background: hot ? `${col}38` : "transparent",
                color: floor ? C.red : C.white,
              }}
            >
              <span style={{ fontSize: 30, letterSpacing: 4, color: floor ? C.red : col }}>{pair}</span>
              <span style={{ textShadow: hot ? extrude(col, 6) : "none" }}>{noBid ? "NO BID" : fx(bid)}</span>
              <span style={{ color: C.dim, fontWeight: 400 }}>{floor ? "" : fx(bid + 0.0005)}</span>
              <span style={{ fontSize: 40, color: floor ? C.dim : drift < 0 ? C.red : C.teal }}>{floor ? "—" : drift < 0 ? "▼" : "▲"}</span>
            </div>
          );
        })}
      </div>
    </>
  );
};

const BigNumber: React.FC<{ d: Big; lt: number }> = ({ d, lt }) => {
  const col = C.teal;
  const k = ip(lt, [0, BEAT * 0.9], [0, 1], (x) => 1 - (1 - x) ** 3);
  const b2 = lt - BEAT;
  return (
    <AbsoluteFill style={{ justifyContent: "center", alignItems: "center", flexDirection: "column", transformStyle: "preserve-3d" }}>
      {[0, 1].map((i) => (
        <div
          key={i}
          style={{
            position: "absolute",
            width: 820 + i * 360,
            height: 820 + i * 360,
            borderRadius: "50%",
            border: `2px solid ${col}${i ? "22" : "44"}`,
            transform: `translateZ(${-260 - i * 260}px) rotateZ(${lt * (i ? -40 : 60)}deg)`,
            borderTopColor: col,
          }}
        />
      ))}
      <div style={{ fontFamily: CN, fontSize: 42, letterSpacing: 10, color: col, fontWeight: 900, transform: "translateZ(110px)" }}>{d.label}</div>
      <div
        style={{
          fontFamily: MONO,
          fontWeight: 700,
          fontSize: 176,
          color: C.white,
          margin: "18px 0 24px",
          textShadow: extrude(col, 14) + (b2 >= 0 ? `, 0 0 50px ${col}` : ""),
          transform: `translateZ(${b2 >= 0 ? 40 * Math.exp(-b2 * 10) : 0}px)`,
        }}
      >
        {d.prefix}
        {fmtInt(d.value * k)}
      </div>
      <div style={{ height: 4, width: 1200 * k, background: col, boxShadow: `0 0 18px ${col}`, transform: "translateZ(30px)" }} />
      <div style={{ fontFamily: MONO, fontSize: 30, color: C.dim, letterSpacing: 12, marginTop: 22, opacity: b2 >= 0 ? 1 : 0.25 }}>{d.sub}</div>
    </AbsoluteFill>
  );
};

const StepChart: React.FC<{ d: Steps; lt: number }> = ({ d, lt }) => {
  const col = d.color ?? C.teal;
  const at = (i: number) => i * (BEAT / 4.5);
  let cur = 0;
  d.steps.forEach((_, i) => {
    if (lt >= at(i)) cur = i;
  });
  const since = lt - at(cur);
  const max = Math.max(...d.steps.map(([, v]) => v ?? 0), 14);
  const curV = d.steps[cur][1];
  const W = 150;
  return (
    <>
      <Title title={d.title} date={d.date} col={col} lt={lt} />
      <div
        style={{
          position: "absolute",
          left: 230,
          top: 250,
          fontFamily: MONO,
          fontWeight: 700,
          fontSize: 150,
          color: curV === null ? C.red : C.white,
          textShadow: extrude(col, 12),
          transform: `translateZ(${120 + 60 * Math.exp(-since * 12)}px)`,
        }}
      >
        {curV === null ? "??" : `${curV.toFixed(2)}%`}
      </div>
      <div
        style={{
          position: "absolute",
          left: 760,
          right: 150,
          bottom: 250,
          height: 520,
          display: "flex",
          alignItems: "flex-end",
          justifyContent: "center",
          gap: 70,
          transformStyle: "preserve-3d",
          transform: "rotateX(14deg) rotateY(-18deg)",
        }}
      >
        {d.steps.map(([label, v], i) => {
          const on = lt >= at(i);
          const grow = on ? ease((lt - at(i)) * 1.6) : 0;
          const h = Math.max(2, ((v ?? max * 0.9) / max) * 440 * grow);
          return (
            <div key={label} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 14, transformStyle: "preserve-3d" }}>
              <div style={{ fontFamily: MONO, fontSize: 30, fontWeight: 700, color: on ? C.white : "transparent", transform: "translateZ(80px)" }}>
                {v === null ? "?" : v.toFixed(2)}
              </div>
              <Box3D w={W} h={h} d={W} col={i === cur ? col : `${col}`} glow={i === cur} hatch={v === null} />
              <div style={{ fontFamily: MONO, fontSize: 22, color: C.dim, letterSpacing: 3, transform: "translateZ(80px)" }}>{label}</div>
            </div>
          );
        })}
      </div>
    </>
  );
};

const TicketCard: React.FC<{ d: Ticket; lt: number }> = ({ d, lt }) => {
  const col = d.color ?? C.teal;
  const b2 = lt - BEAT;
  const sz = b2 >= 0 ? 520 * Math.exp(-b2 * 16) : 0;
  return (
    <div
      style={{
        position: "absolute",
        left: 360,
        top: 250,
        width: 1200,
        padding: "40px 56px 48px",
        transformStyle: "preserve-3d",
        transform: "rotateX(10deg)",
        background: "rgba(12,17,26,0.94)",
        border: `2px solid ${col}`,
        boxShadow: `18px 20px 0 ${shade(col)}, 0 60px 100px rgba(0,0,0,0.7)`,
        fontFamily: MONO,
      }}
    >
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", borderBottom: `1px dashed ${col}88`, paddingBottom: 18 }}>
        <span style={{ fontFamily: CN, fontSize: 46, color: C.white, fontWeight: 900, letterSpacing: 6 }}>{d.header}</span>
        <span style={{ fontSize: 22, color: C.dim, letterSpacing: 5 }}>{d.date}</span>
      </div>
      {d.lines.map(([k, v], i) => {
        const e = ease((lt - i * (BEAT / 7)) * 1.6);
        return (
          <div
            key={k}
            style={{
              display: "flex",
              gap: 40,
              alignItems: "baseline",
              padding: "18px 0",
              borderBottom: `1px solid ${col}22`,
              opacity: e,
              transform: `translateZ(${6 + 200 * (1 - e)}px)`,
            }}
          >
            <span style={{ width: 230, color: col, letterSpacing: 5, fontSize: 26 }}>{k}</span>
            <span style={{ color: C.white, fontWeight: 700, fontSize: 50, fontFamily: /[一-鿿]/.test(v) ? CN : MONO }}>{v}</span>
          </div>
        );
      })}
      {b2 >= 0 ? (
        <div
          style={{
            position: "absolute",
            right: 70,
            bottom: 56,
            border: `6px solid ${C.red}`,
            color: C.red,
            fontWeight: 700,
            fontSize: 58,
            padding: "4px 26px",
            letterSpacing: 8,
            transform: `translateZ(${30 + sz}px) rotateZ(-10deg)`,
            boxShadow: `0 0 30px ${C.redGlow}, ${sz * 0.05 + 6}px ${sz * 0.05 + 8}px 0 rgba(0,0,0,0.5)`,
            background: "rgba(12,17,26,0.85)",
          }}
        >
          {d.stamp}
        </div>
      ) : null}
    </div>
  );
};

const MacroGrid: React.FC<{ d: Macro; lt: number }> = ({ d, lt }) => {
  const col = C.teal;
  return (
    <>
      <Title title={d.title} date={d.date} col={col} lt={lt} />
      <div
        style={{
          position: "absolute",
          left: 230,
          right: 230,
          top: 290,
          bottom: 210,
          display: "grid",
          gridTemplateColumns: "1fr 1fr",
          gap: 34,
          transformStyle: "preserve-3d",
        }}
      >
        {d.tiles.map(([label, value, arrow], i) => {
          const e = ease((lt - i * (BEAT / 5)) * 1.8);
          const ac = arrow ? C.red : C.dim;
          return (
            <div
              key={label}
              style={{
                transformOrigin: "50% 0%",
                transform: `rotateX(${-95 * (1 - e)}deg)`,
                opacity: e > 0.02 ? 1 : 0,
                background: "rgba(12,18,28,0.9)",
                border: `1px solid ${col}44`,
                boxShadow: `12px 14px 0 ${shade(col)}`,
                padding: "26px 40px",
                display: "flex",
                flexDirection: "column",
                justifyContent: "space-between",
              }}
            >
              <div style={{ fontFamily: CN, fontSize: 32, color: C.dim, letterSpacing: 6 }}>{label}</div>
              <div style={{ display: "flex", alignItems: "baseline", gap: 26 }}>
                <span style={{ fontFamily: MONO, fontSize: 92, fontWeight: 700, color: C.white, textShadow: extrude(col, 6) }}>{value}</span>
                <span style={{ fontSize: 60, color: ac }}>{arrow}</span>
              </div>
            </div>
          );
        })}
      </div>
    </>
  );
};

const VersusCard: React.FC<{ d: Versus; lt: number }> = ({ d, lt }) => {
  const b2 = lt - BEAT;
  const eR = b2 >= 0 ? ease(b2 * 1.8) : 0;
  const panel = (x: [string, string, string], col: string, style: React.CSSProperties, since: number) => (
    <div
      style={{
        position: "absolute",
        top: 230,
        height: 620,
        width: 760,
        display: "flex",
        flexDirection: "column",
        justifyContent: "center",
        alignItems: "center",
        gap: 22,
        background: "rgba(12,18,28,0.9)",
        border: `2px solid ${col}88`,
        boxShadow: `0 0 60px ${col}22`,
        ...style,
      }}
    >
      <div style={{ fontFamily: CN, fontSize: 40, color: col, letterSpacing: 8, fontWeight: 900 }}>{x[0]}</div>
      <div style={{ fontFamily: CN, fontSize: 150, color: C.white, fontWeight: 900, textShadow: extrude(col, 10), transform: `translateZ(${40 + 50 * Math.exp(-since * 12)}px)` }}>
        {x[1]}
      </div>
      <div style={{ fontFamily: CN, fontSize: 34, color: C.dim, letterSpacing: 5 }}>{x[2]}</div>
    </div>
  );
  return (
    <>
      {panel(d.left, C.teal, { left: 170, transformOrigin: "100% 50%", transform: "rotateY(16deg)", transformStyle: "preserve-3d" }, lt)}
      {panel(
        d.right,
        C.red,
        { left: 990, transformOrigin: "0% 50%", transform: `rotateY(${-16 - 95 * (1 - eR)}deg)`, transformStyle: "preserve-3d", opacity: b2 >= 0 ? 1 : 0 },
        Math.max(0, b2),
      )}
    </>
  );
};

const WireCard: React.FC<{ d: Wire; lt: number }> = ({ d, lt }) => {
  const n = Math.floor(ip(lt, [0.03, BEAT * 0.7], [0, d.text.length]));
  const b2 = lt - BEAT;
  return (
    <div style={{ position: "absolute", left: 200, right: 200, top: 250, transformStyle: "preserve-3d", transform: "rotateX(16deg)" }}>
      <div style={{ display: "flex", gap: 22, alignItems: "center", fontFamily: MONO, fontSize: 28, letterSpacing: 6 }}>
        <span style={{ background: C.red, color: "#fff", padding: "6px 20px", fontWeight: 700, opacity: Math.floor(lt * 10) % 2 ? 0.55 : 1 }}>WIRE · FLASH</span>
        <span style={{ color: C.dim }}>{d.date}</span>
      </div>
      <div style={{ fontFamily: MONO, fontSize: 76, lineHeight: 1.2, color: C.white, fontWeight: 700, marginTop: 36, minHeight: 190, textShadow: extrude(C.red, 6) }}>
        {d.text.slice(0, n)}
        <span style={{ color: C.red }}>▌</span>
      </div>
      <div style={{ height: 4, width: `${ease(b2 * 1.5) * 100}%`, background: C.red, boxShadow: `0 0 20px ${C.red}`, margin: "26px 0" }} />
      <div
        style={{
          fontFamily: CN,
          fontSize: 54,
          color: C.red,
          letterSpacing: 6,
          fontWeight: 900,
          opacity: b2 >= 0 ? 1 : 0,
          transform: `translateZ(${b2 >= 0 ? 60 * Math.exp(-b2 * 10) + 20 : 0}px)`,
        }}
      >
        {d.sub}
      </div>
    </div>
  );
};

/* ------------------------------------------------------------------ */

const HeadlineCard: React.FC<{ d: Headline; lt: number }> = ({ d, lt }) => {
  const e = ease(lt * 1.3);
  const b2 = lt - BEAT;
  const accent = d.tone === "teal" ? C.teal : C.red;
  const paper = "#E9E3D3";
  const ink = "#16181C";
  return (
    <div
      style={{
        position: "absolute",
        left: 360,
        top: 150,
        width: 1200,
        height: 760,
        background: paper,
        color: ink,
        padding: "34px 54px",
        transformStyle: "preserve-3d",
        transform: `translateZ(${-700 * (1 - e)}px) rotateZ(${-4 + 46 * (1 - e)}deg) rotateX(14deg)`,
        boxShadow: "20px 26px 0 rgba(0,0,0,0.45), 0 60px 120px rgba(0,0,0,0.7)",
        fontFamily: '"Cinzel", Georgia, serif',
      }}
    >
      <div style={{ display: "flex", justifyContent: "space-between", fontFamily: MONO, fontSize: 18, letterSpacing: 4, borderBottom: `2px solid ${ink}`, paddingBottom: 8 }}>
        <span>{d.date}</span>
        <span>FINANCIAL EDITION</span>
      </div>
      <div style={{ textAlign: "center", fontSize: 64, fontWeight: 900, letterSpacing: 10, margin: "10px 0 6px" }}>THE MARKETS</div>
      <div style={{ borderTop: `6px double ${ink}`, marginBottom: 20 }} />
      <div style={{ fontSize: 62, fontWeight: 900, lineHeight: 1.08, letterSpacing: 1 }}>{d.head}</div>
      <div
        style={{
          fontFamily: CN,
          fontSize: 40,
          fontWeight: 900,
          color: accent === C.teal ? "#0B6E70" : "#A1102E",
          marginTop: 16,
          display: "inline-block",
          borderBottom: `5px solid ${accent}`,
          paddingBottom: 4,
          clipPath: `inset(0 ${b2 >= 0 ? 0 : 100}% 0 0)`,
        }}
      >
        {d.sub}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1.2fr 1fr 1fr", gap: 30, marginTop: 30 }}>
        <div style={{ height: 230, background: "#1E232B", position: "relative", overflow: "hidden" }}>
          <svg width="100%" height="100%" viewBox="0 0 300 230" preserveAspectRatio="none">
            <polyline points="0,60 60,70 120,90 160,85 200,130 240,170 300,200" fill="none" stroke={accent} strokeWidth={5} />
            <line x1={0} x2={300} y1={150} y2={150} stroke="#E5173F" strokeDasharray="6 6" strokeWidth={2} />
          </svg>
        </div>
        {[0, 1].map((c) => (
          <div key={c}>
            {new Array(11).fill(0).map((_, i) => (
              <div key={i} style={{ height: 9, margin: "0 0 12px", width: `${70 + rnd(`np${c}${i}`) * 30}%`, background: "#8E8A80", opacity: 0.55 }} />
            ))}
          </div>
        ))}
      </div>
    </div>
  );
};

const CandleCard: React.FC<{ d: Candles; lt: number }> = ({ d, lt }) => {
  const N = 26;
  const W0 = 1240;
  const H0 = 520;
  const lo = 2.74;
  const hi = 2.96;
  const y = (v: number) => H0 - ((v - lo) / (hi - lo)) * H0;
  const b2 = lt - BEAT;
  const shown = Math.min(N, Math.floor(lt / (BEAT * 0.75 / N)) + 1);
  const candles = new Array(N).fill(0).map((_, i) => {
    const u = i / (N - 1);
    const mid = d.from + (d.to - d.from) * (u * (0.7 + 0.3 * u)) + Math.sin(i * 1.7) * 0.008;
    const open = mid + (rnd(`co${i}`) - 0.5) * 0.02;
    const close = mid + (rnd(`cc${i}`) - 0.62) * 0.02;
    const high = Math.max(open, close) + rnd(`ch${i}`) * 0.012;
    const low = Math.min(open, close) - rnd(`cl${i}`) * 0.012;
    return { open, close, high, low };
  });
  const last = candles[Math.min(shown, N) - 1];
  return (
    <>
      <div style={{ position: "absolute", left: 230, top: 120, transform: "translateZ(90px)" }}>
        <div style={{ fontFamily: MONO, fontSize: 22, letterSpacing: 6, color: C.teal }}>{d.date}</div>
        <div style={{ fontFamily: CN, fontSize: 46, fontWeight: 900, color: C.white, letterSpacing: 8 }}>{d.title}</div>
      </div>
      <div
        style={{
          position: "absolute",
          left: 300,
          top: 270,
          width: W0 + 80,
          height: H0 + 80,
          padding: 40,
          background: "rgba(12,18,28,0.85)",
          border: `1px solid ${C.teal}44`,
          boxShadow: `16px 18px 0 ${shade(C.teal)}`,
          transformStyle: "preserve-3d",
        }}
      >
        <svg width={W0} height={H0} style={{ overflow: "visible" }}>
          {[2.75, 2.8, 2.85, 2.9, 2.95].map((v) => (
            <g key={v}>
              <line x1={0} x2={W0} y1={y(v)} y2={y(v)} stroke={C.white} strokeOpacity={0.06} />
              <text x={W0 + 12} y={y(v) + 6} fill={C.dim} fontFamily={MONO} fontSize={18}>
                {v.toFixed(2)}
              </text>
            </g>
          ))}
          <line x1={0} x2={W0} y1={y(2.778)} y2={y(2.778)} stroke={C.red} strokeWidth={b2 >= 0 ? 5 : 3} strokeDasharray="12 8" style={{ filter: `drop-shadow(0 0 ${b2 >= 0 ? 14 : 4}px ${C.red})` }} />
          <text x={8} y={y(2.778) + 34} fill={C.red} fontFamily={MONO} fontSize={24}>
            FLOOR 2.778
          </text>
          {candles.slice(0, shown).map((c, i) => {
            const x = 20 + i * ((W0 - 60) / N);
            const up = c.close >= c.open;
            const col = up ? C.teal : C.red;
            return (
              <g key={i}>
                <line x1={x + 12} x2={x + 12} y1={y(c.high)} y2={y(c.low)} stroke={col} strokeWidth={2} />
                <rect x={x} y={y(Math.max(c.open, c.close))} width={24} height={Math.max(3, Math.abs(y(c.open) - y(c.close)))} fill={col} />
              </g>
            );
          })}
          {b2 >= 0 && last ? (
            <g>
              <line x1={0} x2={W0} y1={y(last.close)} y2={y(last.close)} stroke={C.white} strokeOpacity={0.4} strokeDasharray="4 6" />
              <rect x={W0 - 150} y={y(last.close) - 22} width={150} height={44} fill={C.red} />
              <text x={W0 - 140} y={y(last.close) + 9} fill="#fff" fontFamily={MONO} fontSize={26} fontWeight={700}>
                {last.close.toFixed(4)}
              </text>
            </g>
          ) : null}
        </svg>
      </div>
    </>
  );
};

export const INSERT_CUTS = INSERT_BARS.flatMap((n) => [insertStart(n), insertStart(n) + LEN]);

export const Inserts: React.FC = () => {
  const { t } = useGlobal();
  const idx = INSERT_BARS.findIndex((b) => t >= insertStart(b) && t < insertStart(b) + LEN);
  if (idx < 0) return null;
  const n = INSERT_BARS[idx];
  const t0 = insertStart(n);
  const lt = t - t0;
  const d = DEFS[n](t0);
  const red = (d.kind === "quotes" && d.alert) || d.kind === "wire" || ("color" in d && d.color === C.red) || (d.kind === "headline" && d.tone === "red");
  const col = red ? C.red : C.teal;
  const dir = idx % 2 === 0 ? -1 : 1;
  let body: React.ReactNode = null;
  if (d.kind === "quotes") body = <QuoteBoard d={d} t0={t0} lt={lt} />;
  else if (d.kind === "big") body = <BigNumber d={d} lt={lt} />;
  else if (d.kind === "steps") body = <StepChart d={d} lt={lt} />;
  else if (d.kind === "ticket") body = <TicketCard d={d} lt={lt} />;
  else if (d.kind === "macro") body = <MacroGrid d={d} lt={lt} />;
  else if (d.kind === "versus") body = <VersusCard d={d} lt={lt} />;
  else if (d.kind === "wire") body = <WireCard d={d} lt={lt} />;
  else if (d.kind === "headline") body = <HeadlineCard d={d} lt={lt} />;
  else if (d.kind === "candles") body = <CandleCard d={d} lt={lt} />;
  return (
    <Stage col={col} lt={lt} dir={dir}>
      {body}
    </Stage>
  );
};
