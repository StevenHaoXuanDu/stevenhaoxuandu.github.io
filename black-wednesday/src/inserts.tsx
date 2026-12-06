/**
 * Beat-locked cutaways: clean, pseudo-3D market-data cards that fill the two beats before a
 * downbeat, then hand the picture back to the main shot exactly on the bar line.
 */
import React from "react";
import { AbsoluteFill } from "remotion";
import { BEAT, INSERT_BARS, insertStart, rateAt, usdDemAt } from "./data";
import { useGlobal } from "./deco";
import { C, CN, MONO, fmtInt, ip, rnd } from "./ui";
import { Box3D, GOLD, extrude, shade } from "./three";
import { CandleSVG, genCandles } from "./charts";

const LEN = 2 * BEAT;
const ease = (x: number) => 1 - Math.exp(-Math.max(0, x) * 9);

type Quote = { kind: "quotes"; title: string; date: string; alert?: boolean; noBid?: boolean };
type Big = { kind: "big"; label: string; value: number; prefix?: string; suffix?: string; from?: number; raw?: boolean; color?: string; sub: string };
type Steps = { kind: "steps"; title: string; date: string; steps: [string, number | null][]; color?: string };
type Ticket = { kind: "ticket"; header: string; date: string; lines: [string, string][]; stamp: string; color?: string };
type Macro = { kind: "macro"; title: string; date: string; tiles: [string, string, string][] };
type Versus = { kind: "versus"; left: [string, string, string]; right: [string, string, string] };
type Wire = { kind: "wire"; date: string; text: string; sub: string };
type Headline = { kind: "headline"; date: string; head: string; sub: string; tone?: "red" | "teal" };
type Candles = {
  kind: "candles";
  title: string;
  date: string;
  from: number;
  to: number;
  lo?: number;
  hi?: number;
  ticks?: number[];
  brokenFloor?: boolean;
  noFloor?: boolean;
  mark?: [number, string];
  interval?: string;
  size?: number;
  pin?: boolean;
  ramp?: number;
  n?: number;
};
type Pairs = { kind: "pairs"; title: string; date: string; a: string; b: string; groups: [string, number, number][] };
type Dossier = { kind: "dossier"; mono: string; name: string; cn: string; rows: [string, string][]; stamp: string };
type Clocks = { kind: "clocks"; title: string; date: string; cities: [string, number, number][]; hot: number };
type Band = { kind: "band"; title: string; date: string; rate: number };
type Calendar = { kind: "calendar"; month: string; from: [string, string]; to: [string, string]; note: string };
type Tape = { kind: "tape"; title: string; date: string; rate: number; color?: string };
type Gauge = { kind: "gauge"; title: string; date: string; label: string; color?: string };
type Timeline = { kind: "timeline"; title: string; date: string; items: [string, string, string][] };
type Insert = Quote | Big | Steps | Ticket | Macro | Versus | Wire | Headline | Candles | Dossier | Clocks | Band | Calendar | Tape | Gauge | Timeline | Pairs;

const fx = (v: number) => v.toFixed(4);

const DEFS: Record<number, (t0: number) => Insert> = {
  2: () => ({ kind: "big", label: "英格兰银行 · 成立于", value: 1694, from: 1992, raw: true, sub: "298 YEARS · THREADNEEDLE STREET" }),
  5: () => ({
    kind: "dossier",
    mono: "GS",
    name: "GEORGE SOROS",
    cn: "乔治·索罗斯",
    rows: [
      ["BORN", "1930 · BUDAPEST"],
      ["FUND", "QUANTUM FUND · NEW YORK"],
      ["TRADER", "S. DRUCKENMILLER"],
    ],
    stamp: "TARGET: GBP",
  }),
  16: () => ({ kind: "headline", date: "WEDNESDAY 3 OCTOBER 1990", head: "GERMANY IS UNITED", sub: "两德统一 · 马克走强", tone: "teal" }),
  28: (t0) => ({ kind: "band", title: "英镑 · 在区间里的位置", date: "ERM BAND · SEP 1992", rate: rateAt(t0) }),
  49: () => ({ kind: "calendar", month: "SEPTEMBER 1992", from: ["15", "TUESDAY"], to: ["16", "WEDNESDAY"], note: "BLACK WEDNESDAY · 黑色星期三" }),
  54: () => ({ kind: "tape", title: "英格兰银行 · 买单", date: "16 SEP 1992 · LIVE", rate: 2.778 }),
  74: () => ({ kind: "big", label: "瑞典央行 · 边际利率", value: 500, suffix: "%", sub: "SWEDEN · SAME WEEK", color: C.red }),
  80: () => ({ kind: "gauge", title: "英格兰银行 · 外汇储备", date: "16 SEP 1992", label: "RESERVES", color: C.red }),
  85: () => ({ kind: "headline", date: "THURSDAY 17 SEPTEMBER 1992", head: "STERLING CRASHES OUT OF THE ERM", sub: "英镑退出欧洲汇率机制", tone: "red" }),
  87: () => ({
    kind: "candles",
    title: "英镑兑马克 · 退出之后",
    date: "SEP — OCT 1992",
    from: 2.79,
    to: 2.42,
    lo: 2.3,
    hi: 2.9,
    ticks: [2.4, 2.5, 2.6, 2.7, 2.8],
    brokenFloor: true,
    interval: "1D",
    size: 0.03,
    ramp: 0.6,
  }),
  93: () => ({
    kind: "timeline",
    title: "之后",
    date: "AFTERMATH",
    items: [
      ["1992.10", "INFLATION TARGETING", "英国改行通胀目标制"],
      ["1997", "BoE INDEPENDENCE", "英格兰银行获得独立"],
      ["1999", "EURO LAUNCHED", "欧元诞生 · 英国缺席"],
    ],
  }),
  7: () => ({
    kind: "candles",
    title: "英镑兑马克 · 入场之前",
    date: "GBP/DEM · 1990",
    interval: "1D",
    from: 2.84,
    to: 2.95,
    lo: 2.78,
    hi: 3.02,
    size: 0.012,
    ticks: [2.8, 2.85, 2.9, 2.95, 3.0],
    noFloor: true,
    mark: [2.95, "ERM CENTRAL 2.95"],
  }),
  10: () => ({ kind: "headline", date: "TUESDAY 9 OCTOBER 1990", head: "STERLING JOINS THE ERM", sub: "英镑加入欧洲汇率机制 · 中心汇率 2.95", tone: "teal" }),
  20: () => ({ kind: "headline", date: "SEPTEMBER 1992", head: "RECESSION DEEPENS — POUND UNDER PRESSURE", sub: "衰退加深 · 英镑承压", tone: "red" }),
  32: (t0) => ({ kind: "candles", title: "英镑兑马克 · 日线", date: "GBP/DEM · 1992", interval: "1D", from: 2.93, to: rateAt(t0), size: 0.013, ramp: 0.5 }),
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
    kind: "pairs",
    title: "英德利率 · 剪刀差",
    date: "1990 — 1992",
    a: "英国 · 基准利率",
    b: "德国 · 贴现率",
    groups: [
      ["OCT 90", 14.0, 6.0],
      ["DEC 91", 10.5, 8.0],
      ["AUG 92", 10.0, 8.75],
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
  26: () => ({
    kind: "clocks",
    title: "外汇市场 · 永不收盘",
    date: "SEP 1992 · 24H",
    cities: [
      ["LONDON", 13, 0],
      ["FRANKFURT", 14, 0],
      ["NEW YORK", 8, 0],
      ["TOKYO", 21, 0],
    ],
    hot: 2,
  }),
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
  64: () => ({
    kind: "candles",
    title: "英镑兑马克 · 贴着底线",
    date: "16 SEP 1992 · LIVE",
    interval: "5M",
    from: 2.7798,
    to: 2.7784,
    lo: 2.7735,
    hi: 2.7855,
    size: 0.0011,
    pin: true,
    ramp: 2.4,
    ticks: [2.775, 2.778, 2.781, 2.784],
  }),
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
  const col = d.color ?? C.teal;
  const v0 = d.from ?? 0;
  const show = (x: number) => (d.raw ? String(Math.round(x)) : fmtInt(x));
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
        {show(v0 + (d.value - v0) * k)}
        {d.suffix}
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
  const N = d.n ?? 30;
  const W0 = 1240;
  const H0 = 560;
  const VOL = 120;
  const lo = d.lo ?? 2.74;
  const hi = d.hi ?? 2.96;
  const ph = H0 - VOL - 18;
  const y = (v: number) => ph - ((v - lo) / (hi - lo)) * ph;
  const col0 = d.brokenFloor || d.pin ? C.red : C.teal;
  const b2 = lt - BEAT;
  const data = genCandles(d.title, N, d.from, d.to, d.size ?? 0.012, { pin: d.pin ? 2.778 : undefined, ramp: d.ramp });
  const shown = Math.min(N, lt / ((BEAT * 0.8) / N) + 1);
  const last = data[Math.max(0, Math.min(N, Math.floor(shown)) - 1)];
  const pop = b2 >= 0 ? Math.exp(-b2 * 8) : 0;
  const ticks = d.ticks ?? [0.1, 0.3, 0.5, 0.7, 0.9].map((k) => lo + (hi - lo) * k);
  const dec = hi - lo < 0.05 ? 3 : 2;
  const step = W0 / N;
  const lastX = (Math.floor(shown) - 1) * step + step / 2;
  return (
    <>
      <div style={{ position: "absolute", left: 230, top: 110, transform: "translateZ(90px)" }}>
        <div style={{ fontFamily: MONO, fontSize: 22, letterSpacing: 6, color: col0, display: "flex", gap: 14 }}>
          <span style={{ color: C.red, opacity: Math.floor(lt * 8) % 2 ? 0.3 : 1 }}>●</span>
          {d.date}
        </div>
        <div style={{ fontFamily: CN, fontSize: 46, fontWeight: 900, color: C.white, letterSpacing: 8 }}>{d.title}</div>
      </div>
      <div
        style={{
          position: "absolute",
          left: 270,
          top: 240,
          width: W0 + 80,
          height: H0 + 80,
          padding: 40,
          background: "rgba(12,18,28,0.88)",
          border: `1px solid ${col0}44`,
          boxShadow: `16px 18px 0 ${shade(col0)}`,
          transformStyle: "preserve-3d",
        }}
      >
        <div style={{ position: "absolute", left: 40, top: 10, display: "flex", gap: 10, fontFamily: MONO, fontSize: 16, letterSpacing: 3 }}>
          {["5M", "1H", "1D", "1W"].map((iv) => (
            <span key={iv} style={{ padding: "2px 10px", color: iv === d.interval ? "#0B0E14" : C.dim, background: iv === d.interval ? col0 : "transparent", border: `1px solid ${col0}55` }}>
              {iv}
            </span>
          ))}
          <span style={{ color: GOLD, marginLeft: 18 }}>— MA5</span>
        </div>
        <svg width={W0} height={H0} style={{ overflow: "visible" }}>
          {ticks.map((v) => (
            <g key={v}>
              <line x1={0} x2={W0} y1={y(v)} y2={y(v)} stroke={C.white} strokeOpacity={0.07} />
              <text x={W0 + 12} y={y(v) + 6} fill={C.dim} fontFamily={MONO} fontSize={18}>
                {v.toFixed(dec)}
              </text>
            </g>
          ))}
          {new Array(6).fill(0).map((_, i) => (
            <line key={i} x1={(i / 5) * W0} x2={(i / 5) * W0} y1={0} y2={H0} stroke={C.white} strokeOpacity={0.04} />
          ))}
          {!d.noFloor ? (
            <>
              <line
                x1={0}
                x2={W0}
                y1={y(2.778)}
                y2={y(2.778)}
                stroke={C.red}
                strokeWidth={d.brokenFloor ? 2 : b2 >= 0 ? 5 : 3}
                strokeOpacity={d.brokenFloor ? 0.45 : 1}
                strokeDasharray={d.brokenFloor ? "4 14" : "12 8"}
                style={{ filter: `drop-shadow(0 0 ${b2 >= 0 && !d.brokenFloor ? 14 : 4}px ${C.red})` }}
              />
              <text x={8} y={y(2.778) - 14} fill={C.red} fontFamily={MONO} fontSize={24} opacity={d.brokenFloor ? 0.6 : 1}>
                {d.brokenFloor ? "OLD FLOOR 2.778 · BROKEN" : "FLOOR 2.778"}
              </text>
            </>
          ) : null}
          {d.mark ? (
            <>
              <line x1={0} x2={W0} y1={y(d.mark[0])} y2={y(d.mark[0])} stroke={GOLD} strokeWidth={2} strokeDasharray="10 8" strokeOpacity={0.8} />
              <text x={8} y={y(d.mark[0]) - 12} fill={GOLD} fontFamily={MONO} fontSize={22}>
                {d.mark[1]}
              </text>
            </>
          ) : null}
          <CandleSVG data={data} shown={shown} w={W0} h={H0} lo={lo} hi={hi} volH={VOL} ma={5} pop={pop} />
          {b2 >= 0 && last ? (
            <g>
              <line x1={lastX} x2={lastX} y1={0} y2={H0} stroke={C.white} strokeOpacity={0.35} strokeDasharray="4 6" />
              <line x1={0} x2={W0} y1={y(last.c)} y2={y(last.c)} stroke={C.white} strokeOpacity={0.4} strokeDasharray="4 6" />
              <rect x={W0 + 4} y={y(last.c) - 20} width={124} height={40} fill={last.c < last.o ? C.red : C.teal} />
              <text x={W0 + 12} y={y(last.c) + 9} fill="#fff" fontFamily={MONO} fontSize={22} fontWeight={700}>
                {last.c.toFixed(4)}
              </text>
            </g>
          ) : null}
        </svg>
      </div>
    </>
  );
};

const PairsCard: React.FC<{ d: Pairs; lt: number }> = ({ d, lt }) => {
  const b2 = lt - BEAT;
  const at = (i: number) => i * (BEAT / 4);
  const first = d.groups[0];
  const lastG = d.groups[d.groups.length - 1];
  const g0 = first[1] - first[2];
  const g1 = lastG[1] - lastG[2];
  const gk = ip(lt, [BEAT * 0.2, BEAT * 1.2], [0, 1], (x) => 1 - (1 - x) ** 3);
  const gap = g0 + (g1 - g0) * gk;
  const BW = 120;
  return (
    <>
      <Title title={d.title} date={d.date} col={C.teal} lt={lt} />
      <div style={{ position: "absolute", left: 230, top: 290, fontFamily: MONO, transform: "translateZ(110px)" }}>
        <div style={{ fontFamily: CN, fontSize: 34, color: C.dim, letterSpacing: 6 }}>利差 · SPREAD</div>
        <div style={{ fontSize: 150, fontWeight: 700, color: b2 >= 0 ? C.red : C.white, textShadow: extrude(b2 >= 0 ? C.red : C.teal, 12), transform: `translateZ(${b2 >= 0 ? 60 * Math.exp(-b2 * 12) : 0}px)` }}>
          {gap.toFixed(2)}
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 14, marginTop: 30, fontSize: 26 }}>
          {(
            [
              [C.teal, d.a],
              [GOLD, d.b],
            ] as [string, string][]
          ).map(([c, lab]) => (
            <div key={lab} style={{ display: "flex", alignItems: "center", gap: 16, fontFamily: CN, color: C.white, letterSpacing: 4 }}>
              <span style={{ width: 34, height: 20, background: c, display: "inline-block" }} />
              {lab}
            </div>
          ))}
        </div>
      </div>
      <div
        style={{
          position: "absolute",
          left: 780,
          right: 140,
          bottom: 240,
          height: 560,
          display: "flex",
          alignItems: "flex-end",
          justifyContent: "center",
          gap: 90,
          transformStyle: "preserve-3d",
          transform: "rotateX(14deg) rotateY(-20deg)",
        }}
      >
        {d.groups.map(([lab, a, b], i) => {
          const on = lt >= at(i);
          const grow = on ? ease((lt - at(i)) * 1.6) : 0;
          return (
            <div key={lab} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 14, transformStyle: "preserve-3d" }}>
              <div style={{ display: "flex", alignItems: "flex-end", gap: 18, transformStyle: "preserve-3d" }}>
                {(
                  [
                    [a, C.teal],
                    [b, GOLD],
                  ] as [number, string][]
                ).map(([v, c], k) => (
                  <div key={k} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 10, transformStyle: "preserve-3d" }}>
                    <div style={{ fontFamily: MONO, fontSize: 28, fontWeight: 700, color: on ? C.white : "transparent", transform: "translateZ(70px)" }}>{v.toFixed(2)}</div>
                    <Box3D w={BW} h={Math.max(2, (v / 15) * 440 * grow)} d={BW} col={c} glow={b2 >= 0 && i === d.groups.length - 1} />
                  </div>
                ))}
              </div>
              <div style={{ fontFamily: MONO, fontSize: 24, color: C.dim, letterSpacing: 3, transform: "translateZ(70px)" }}>{lab}</div>
            </div>
          );
        })}
      </div>
    </>
  );
};

/* ------------------------------------------------------------------ */

const DossierCard: React.FC<{ d: Dossier; lt: number }> = ({ d, lt }) => {
  const col = C.teal;
  const b2 = lt - BEAT;
  const e = ease(lt * 1.2);
  const scan = (lt / LEN) % 1;
  return (
    <div
      style={{
        position: "absolute",
        left: 250,
        top: 190,
        width: 1420,
        height: 640,
        display: "flex",
        gap: 60,
        padding: 50,
        background: "rgba(12,18,28,0.92)",
        border: `1px solid ${col}66`,
        boxShadow: `18px 20px 0 ${shade(col)}, 0 60px 120px rgba(0,0,0,0.6)`,
        transformStyle: "preserve-3d",
        transform: `rotateX(${8 * (1 - e) + 4}deg)`,
      }}
    >
      <div
        style={{
          position: "relative",
          width: 420,
          height: 540,
          flexShrink: 0,
          overflow: "hidden",
          border: `2px solid ${col}88`,
          background: `repeating-linear-gradient(0deg, ${col}10 0 2px, transparent 2px 6px), radial-gradient(circle at 50% 38%, ${col}33, transparent 65%)`,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          transform: "translateZ(40px)",
        }}
      >
        <svg width={300} height={380} viewBox="0 0 300 380" style={{ position: "absolute", top: 90, opacity: 0.55 }}>
          <ellipse cx={150} cy={120} rx={78} ry={96} fill="none" stroke={col} strokeWidth={3} />
          <path d="M30 380 C40 260 100 230 150 230 C200 230 260 260 270 380" fill="none" stroke={col} strokeWidth={3} />
        </svg>
        <div style={{ fontFamily: '"Cinzel", Georgia, serif', fontSize: 150, fontWeight: 900, color: C.white, textShadow: extrude(col, 10), transform: "translateZ(30px)" }}>{d.mono}</div>
        <div style={{ position: "absolute", left: 0, right: 0, top: `${scan * 100}%`, height: 3, background: col, boxShadow: `0 0 18px ${col}`, opacity: 0.8 }} />
        {[0, 1, 2, 3].map((i) => (
          <div
            key={i}
            style={{
              position: "absolute",
              width: 34,
              height: 34,
              borderColor: col,
              borderStyle: "solid",
              borderWidth: 0,
              [i < 2 ? "top" : "bottom"]: 14,
              [i % 2 ? "right" : "left"]: 14,
              ...(i === 0 ? { borderTopWidth: 4, borderLeftWidth: 4 } : i === 1 ? { borderTopWidth: 4, borderRightWidth: 4 } : i === 2 ? { borderBottomWidth: 4, borderLeftWidth: 4 } : { borderBottomWidth: 4, borderRightWidth: 4 }),
            }}
          />
        ))}
      </div>
      <div style={{ flex: 1, fontFamily: MONO, transformStyle: "preserve-3d" }}>
        <div style={{ fontSize: 22, letterSpacing: 8, color: col }}>FILE · 1992 · CONFIDENTIAL</div>
        <div style={{ fontSize: 78, fontWeight: 700, color: C.white, marginTop: 10, textShadow: extrude(col, 6), transform: "translateZ(50px)" }}>{d.name}</div>
        <div style={{ fontFamily: CN, fontSize: 44, color: C.white, letterSpacing: 10, marginTop: 4, opacity: 0.85 }}>{d.cn}</div>
        <div style={{ height: 2, background: `${col}55`, margin: "26px 0 10px" }} />
        {d.rows.map(([k, v], i) => {
          const ei = ease((lt - 0.1 - i * (BEAT / 6)) * 1.8);
          return (
            <div key={k} style={{ display: "flex", gap: 30, padding: "12px 0", opacity: ei, transform: `translateZ(${6 + 160 * (1 - ei)}px)` }}>
              <span style={{ width: 170, color: col, letterSpacing: 5, fontSize: 26 }}>{k}</span>
              <span style={{ color: C.white, fontSize: 40, fontWeight: 700 }}>{v}</span>
            </div>
          );
        })}
      </div>
      {b2 >= 0 ? (
        <div
          style={{
            position: "absolute",
            right: 50,
            bottom: 34,
            border: `6px solid ${C.red}`,
            color: C.red,
            fontFamily: MONO,
            fontWeight: 700,
            fontSize: 54,
            padding: "4px 24px",
            letterSpacing: 6,
            transform: `translateZ(${40 + 480 * Math.exp(-b2 * 16)}px) rotateZ(-8deg)`,
            background: "rgba(12,17,26,0.85)",
            boxShadow: `0 0 30px ${C.redGlow}`,
          }}
        >
          {d.stamp}
        </div>
      ) : null}
    </div>
  );
};

const Dial: React.FC<{ h: number; m: number; k: number; col: string; hot: boolean }> = ({ h, m, k, col, hot }) => {
  const am = ((m + (h % 12) * 60) / 720) * 360 * k;
  const mm = (m / 60) * 360 * k + 360 * 2 * k;
  return (
    <svg width={300} height={300} viewBox="-150 -150 300 300">
      <circle r={140} fill="rgba(10,15,24,0.95)" stroke={col} strokeOpacity={hot ? 1 : 0.5} strokeWidth={hot ? 6 : 3} style={{ filter: hot ? `drop-shadow(0 0 18px ${col})` : "none" }} />
      {new Array(60).fill(0).map((_, i) => {
        const a = (i / 60) * Math.PI * 2;
        const big = i % 5 === 0;
        return (
          <line key={i} x1={Math.sin(a) * (big ? 108 : 120)} y1={-Math.cos(a) * (big ? 108 : 120)} x2={Math.sin(a) * 128} y2={-Math.cos(a) * 128} stroke={C.white} strokeOpacity={big ? 0.9 : 0.3} strokeWidth={big ? 4 : 1.5} />
        );
      })}
      <line x1={0} y1={0} x2={0} y2={-66} stroke={C.white} strokeWidth={9} strokeLinecap="round" transform={`rotate(${am})`} />
      <line x1={0} y1={0} x2={0} y2={-104} stroke={C.white} strokeWidth={5} strokeLinecap="round" transform={`rotate(${mm})`} />
      <circle r={9} fill={col} />
    </svg>
  );
};

const ClocksCard: React.FC<{ d: Clocks; lt: number }> = ({ d, lt }) => {
  const b2 = lt - BEAT;
  return (
    <>
      <Title title={d.title} date={d.date} col={C.teal} lt={lt} />
      <div style={{ position: "absolute", left: 150, right: 150, top: 330, display: "flex", justifyContent: "space-between", transformStyle: "preserve-3d" }}>
        {d.cities.map(([city, h, m], i) => {
          const e = ease((lt - i * (BEAT / 6)) * 1.6);
          const k = ip(lt, [i * (BEAT / 6), BEAT * 0.85], [0, 1], (x) => 1 - (1 - x) ** 3);
          const hot = i === d.hot && b2 >= 0;
          const col = i === d.hot ? C.teal : C.tealDim;
          return (
            <div
              key={city}
              style={{
                display: "flex",
                flexDirection: "column",
                alignItems: "center",
                gap: 22,
                opacity: e,
                transform: `translateZ(${(hot ? 60 + 80 * Math.exp(-b2 * 12) : 0) + 200 * (1 - e)}px) rotateY(${(i - 1.5) * -8}deg)`,
              }}
            >
              <Dial h={h} m={m} k={k} col={col} hot={hot} />
              <div style={{ fontFamily: MONO, fontSize: 34, fontWeight: 700, letterSpacing: 6, color: hot ? C.teal : C.white }}>{city}</div>
              <div style={{ fontFamily: MONO, fontSize: 52, color: hot ? C.white : C.dim, textShadow: hot ? extrude(C.teal, 6) : "none" }}>
                {String(h).padStart(2, "0")}:{String(m).padStart(2, "0")}
              </div>
            </div>
          );
        })}
      </div>
    </>
  );
};

const BandCard: React.FC<{ d: Band; lt: number }> = ({ d, lt }) => {
  const lo = 2.778;
  const hi = 3.132;
  const X0 = 260;
  const X1 = 1660;
  const x = (v: number) => X0 + ((v - lo) / (hi - lo)) * (X1 - X0);
  const b2 = lt - BEAT;
  const k = ease(lt * 1.1);
  const cur = 2.95 + (d.rate - 2.95) * k;
  const gap = ((d.rate - lo) / lo) * 100;
  return (
    <>
      <Title title={d.title} date={d.date} col={C.teal} lt={lt} />
      <div style={{ position: "absolute", left: 0, top: 0, width: 1920, height: 1080, transformStyle: "preserve-3d", transform: "rotateX(18deg)" }}>
        <div style={{ position: "absolute", left: X0, top: 470, width: X1 - X0, height: 130, transformStyle: "preserve-3d" }}>
          <Box3D w={X1 - X0} h={130} d={120} col="#17565B" />
        </div>
        <div style={{ position: "absolute", left: X0, top: 470, width: 220, height: 130, background: `linear-gradient(90deg, ${C.red}cc, transparent)`, transform: "translateZ(62px)", opacity: b2 >= 0 ? 0.6 + 0.4 * Math.exp(-b2 * 8) : 0.35 }} />
        {(
          [
            [lo, "FLOOR", C.red],
            [2.95, "CENTRAL", C.white],
            [hi, "CEILING", C.teal],
          ] as [number, string, string][]
        ).map(([v, lab, c]) => (
          <div key={lab} style={{ position: "absolute", left: x(v) - 100, width: 200, top: 340, textAlign: "center", fontFamily: MONO, transform: "translateZ(70px)" }}>
            <div style={{ fontSize: 22, letterSpacing: 5, color: c }}>{lab}</div>
            <div style={{ fontSize: 44, fontWeight: 700, color: C.white }}>{v.toFixed(3)}</div>
            <div style={{ width: 3, height: 70, background: c, margin: "8px auto 0" }} />
          </div>
        ))}
        <div style={{ position: "absolute", left: x(cur) - 20, top: 440, width: 40, height: 190, background: C.white, boxShadow: `0 0 30px ${C.white}`, transform: "translateZ(90px)" }} />
        <div style={{ position: "absolute", left: x(cur) - 160, width: 320, top: 650, textAlign: "center", fontFamily: MONO, transform: "translateZ(90px)" }}>
          <div style={{ fontSize: 64, fontWeight: 700, color: C.white, textShadow: extrude(C.teal, 6) }}>{cur.toFixed(4)}</div>
        </div>
      </div>
      <div style={{ position: "absolute", left: 0, right: 0, top: 770, textAlign: "center", fontFamily: CN, fontSize: 46, fontWeight: 900, color: C.red, letterSpacing: 8, opacity: b2 >= 0 ? 1 : 0, transform: `translateZ(${b2 >= 0 ? 40 * Math.exp(-b2 * 10) + 20 : 0}px)` }}>
        距离底线，只剩 {gap.toFixed(1)}%
      </div>
    </>
  );
};

const CalendarCard: React.FC<{ d: Calendar; lt: number }> = ({ d, lt }) => {
  const flip = ip(lt, [BEAT * 0.55, BEAT * 1.0], [0, 1], (x) => x * x);
  const b2 = lt - BEAT;
  const page = (day: [string, string], red: boolean): React.CSSProperties => ({
    position: "absolute",
    inset: 0,
    background: "#ECE6D6",
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    justifyContent: "center",
    color: red ? "#A1102E" : "#16181C",
  });
  const face = (day: [string, string], red: boolean) => (
    <>
      <div style={{ fontFamily: MONO, fontWeight: 700, fontSize: 300, lineHeight: 1 }}>{day[0]}</div>
      <div style={{ fontFamily: '"Cinzel", Georgia, serif', fontWeight: 900, fontSize: 56, letterSpacing: 12, marginTop: 10 }}>{day[1]}</div>
      {red ? null : <div style={{ height: 1 }} />}
    </>
  );
  return (
    <>
      <div style={{ position: "absolute", left: 610, top: 150, width: 700, height: 700, transformStyle: "preserve-3d", transform: "rotateX(8deg)" }}>
        <div style={{ position: "absolute", left: 0, top: 0, right: 0, height: 120, background: C.red, color: "#fff", fontFamily: MONO, fontSize: 40, fontWeight: 700, letterSpacing: 10, display: "flex", alignItems: "center", justifyContent: "center", transform: "translateZ(4px)" }}>
          {d.month}
        </div>
        <div style={{ position: "absolute", left: 0, top: 120, right: 0, bottom: 0, transformStyle: "preserve-3d", boxShadow: "20px 24px 0 rgba(0,0,0,0.45)" }}>
          <div style={page(d.to, true)}>{face(d.to, true)}</div>
          <div
            style={{
              ...page(d.from, false),
              transformOrigin: "50% 0%",
              transform: `translateZ(2px) rotateX(${flip * 175}deg)`,
              backfaceVisibility: "hidden",
              filter: `brightness(${1 - flip * 0.5})`,
            }}
          >
            {face(d.from, false)}
          </div>
        </div>
        {[0, 1, 2, 3, 4].map((i) => (
          <div key={i} style={{ position: "absolute", top: -26, left: 90 + i * 120, width: 26, height: 70, borderRadius: 13, background: "#9AA3AD", boxShadow: "0 4px 0 #444", transform: "translateZ(10px)" }} />
        ))}
      </div>
      <div style={{ position: "absolute", left: 1380, top: 420, width: 460, fontFamily: MONO, fontSize: 52, fontWeight: 700, lineHeight: 1.1, letterSpacing: 6, color: C.red, opacity: b2 >= 0 ? 1 : 0, textShadow: extrude(C.red, 6), transform: `translateZ(${b2 >= 0 ? 80 * Math.exp(-b2 * 10) + 30 : 0}px)` }}>
        {d.note.split(" · ")[0]}
        <div style={{ fontFamily: CN, fontSize: 44, color: C.white, letterSpacing: 10, marginTop: 18, textShadow: "none" }}>{d.note.split(" · ")[1]}</div>
      </div>
    </>
  );
};

const TapeCard: React.FC<{ d: Tape; lt: number }> = ({ d, lt }) => {
  const col = d.color ?? C.teal;
  const per = BEAT / 7;
  const n = Math.min(14, Math.floor(lt / per) + 1);
  const rows = new Array(n).fill(0).map((_, i) => i);
  const drain = ip(lt, [0, LEN], [1, 0.34]);
  const b2 = lt - BEAT;
  return (
    <>
      <Title title={d.title} date={d.date} col={col} lt={lt} />
      <div style={{ position: "absolute", left: 230, top: 280, width: 1000, height: 600, overflow: "hidden", background: "rgba(12,18,28,0.88)", border: `1px solid ${col}44`, boxShadow: `16px 18px 0 ${shade(col)}`, fontFamily: MONO }}>
        {rows
          .slice(-8)
          .reverse()
          .map((i, j) => {
            const since = lt - i * per;
            const sec = 40 + i * 3;
            return (
              <div
                key={i}
                style={{
                  display: "grid",
                  gridTemplateColumns: "190px 150px 1fr 220px",
                  alignItems: "center",
                  padding: "0 34px",
                  height: 72,
                  borderBottom: `1px solid ${col}22`,
                  background: j === 0 ? `${col}${since < 0.12 ? "55" : "22"}` : "transparent",
                  fontSize: 32,
                  color: C.white,
                }}
              >
                <span style={{ color: C.dim }}>10:{String(sec).padStart(2, "0")}:{String((i * 17) % 60).padStart(2, "0")}</span>
                <span style={{ color: col, fontWeight: 700 }}>BUY £</span>
                <span>
                  <span style={{ display: "inline-block", height: 18, width: 60 + rnd(`tp${i}`) * 300, background: col, opacity: 0.75 }} />
                </span>
                <span style={{ fontWeight: 700 }}>@ {d.rate.toFixed(4)}</span>
              </div>
            );
          })}
      </div>
      <div style={{ position: "absolute", left: 1320, top: 280, width: 360, height: 600, transformStyle: "preserve-3d" }}>
        <div style={{ fontFamily: MONO, fontSize: 24, color: C.dim, letterSpacing: 6 }}>RESERVES</div>
        <div style={{ position: "relative", marginTop: 20, width: 200, height: 480, border: `3px solid ${col}88`, background: "rgba(12,18,28,0.9)" }}>
          <div style={{ position: "absolute", left: 0, right: 0, bottom: 0, height: `${drain * 100}%`, background: `linear-gradient(${C.red}, ${C.red}88)`, boxShadow: `0 0 30px ${C.redGlow}` }} />
          <div style={{ position: "absolute", left: 230, bottom: `${drain * 100}%`, fontFamily: MONO, fontSize: 52, fontWeight: 700, color: C.white, translate: "0px 50%", textShadow: b2 >= 0 ? extrude(C.red, 6) : "none" }}>
            ▼
          </div>
        </div>
      </div>
    </>
  );
};

const GaugeCard: React.FC<{ d: Gauge; lt: number }> = ({ d, lt }) => {
  const col = d.color ?? C.red;
  const k = ip(lt, [0, BEAT * 1.1], [0, 1], (x) => 1 - (1 - x) ** 3);
  const b2 = lt - BEAT;
  const shake = b2 >= 0 ? Math.sin(lt * 90) * 1.5 * Math.exp(-b2 * 6) : 0;
  const ang = 70 - 135 * k + shake;
  const R = 360;
  return (
    <>
      <Title title={d.title} date={d.date} col={col} lt={lt} />
      <div style={{ position: "absolute", left: 960 - R - 40, top: 230, width: 2 * R + 80, height: R + 160, transformStyle: "preserve-3d", transform: "rotateX(16deg)" }}>
        <svg width={2 * R + 80} height={R + 120} viewBox={`${-R - 40} ${-R - 40} ${2 * R + 80} ${R + 120}`} style={{ overflow: "visible" }}>
          <path d={`M ${-R} 0 A ${R} ${R} 0 0 1 ${R} 0`} fill="rgba(12,18,28,0.9)" stroke={`${col}66`} strokeWidth={4} />
          {new Array(41).fill(0).map((_, i) => {
            const a = (-90 + (i / 40) * 180) * (Math.PI / 180);
            const big = i % 5 === 0;
            const danger = i < 10;
            return (
              <line
                key={i}
                x1={Math.sin(a) * (R - (big ? 70 : 40))}
                y1={-Math.cos(a) * (R - (big ? 70 : 40))}
                x2={Math.sin(a) * (R - 16)}
                y2={-Math.cos(a) * (R - 16)}
                stroke={danger ? C.red : C.white}
                strokeOpacity={big ? 0.95 : 0.45}
                strokeWidth={big ? 6 : 2}
              />
            );
          })}
          <path d={`M ${-R + 16} 0 A ${R - 16} ${R - 16} 0 0 1 ${Math.sin(-1.5708 + 0.7854) * (R - 16)} ${-Math.cos(-1.5708 + 0.7854) * (R - 16)}`} fill="none" stroke={C.red} strokeWidth={16} strokeOpacity={b2 >= 0 ? 0.5 + 0.5 * Math.abs(Math.sin(lt * 20)) : 0.4} />
          <text x={-R + 90} y={-30} fill={C.red} fontFamily={MONO} fontSize={60} fontWeight={700}>
            E
          </text>
          <text x={R - 130} y={-30} fill={C.white} fontFamily={MONO} fontSize={60} fontWeight={700}>
            F
          </text>
          <g transform={`rotate(${ang})`}>
            <polygon points={`-12,0 0,${-R + 60} 12,0`} fill={C.white} style={{ filter: `drop-shadow(0 0 14px ${col})` }} />
          </g>
          <circle r={34} fill={col} />
          <text x={0} y={90} textAnchor="middle" fill={C.dim} fontFamily={MONO} fontSize={30} letterSpacing={10}>
            {d.label}
          </text>
        </svg>
      </div>
      <div style={{ position: "absolute", left: 0, right: 0, top: 740, textAlign: "center", fontFamily: MONO, fontSize: 84, fontWeight: 700, color: C.red, letterSpacing: 20, opacity: b2 >= 0 ? (Math.floor(lt * 12) % 2 ? 0.6 : 1) : 0, textShadow: extrude(C.red, 8) }}>
        EMPTY
      </div>
    </>
  );
};

const TimelineCard: React.FC<{ d: Timeline; lt: number }> = ({ d, lt }) => {
  const col = C.teal;
  const b2 = lt - BEAT;
  const draw = ease(lt * 1.4);
  return (
    <>
      <Title title={d.title} date={d.date} col={col} lt={lt} />
      <div style={{ position: "absolute", left: 200, right: 200, top: 300, height: 520, transformStyle: "preserve-3d", transform: "rotateX(14deg) rotateY(-6deg)" }}>
        <div style={{ position: "absolute", left: 0, top: 173, height: 4, width: `${draw * 100}%`, background: col, boxShadow: `0 0 20px ${col}`, transform: "translateZ(20px)" }} />
        {d.items.map(([yr, en, cn], i) => {
          const at = i * (BEAT / 3.2);
          const e = ease((lt - at) * 1.7);
          const hot = i === d.items.length - 1 && b2 >= 0;
          const x = (i / (d.items.length - 1)) * 1100;
          return (
            <div key={yr} style={{ position: "absolute", left: x, top: 0, width: 420, transformStyle: "preserve-3d", opacity: e, transform: `translateZ(${(hot ? 70 * Math.exp(-b2 * 10) + 30 : 10) + 220 * (1 - e)}px)` }}>
              <div style={{ fontFamily: MONO, fontSize: 84, fontWeight: 700, color: C.white, textShadow: extrude(hot ? C.red : col, 8) }}>{yr}</div>
              <div style={{ width: 28, height: 28, borderRadius: 14, background: hot ? C.red : col, margin: "60px 0 36px", boxShadow: `0 0 24px ${hot ? C.red : col}` }} />
              <div style={{ fontFamily: MONO, fontSize: 26, letterSpacing: 5, color: hot ? C.red : col }}>{en}</div>
              <div style={{ fontFamily: CN, fontSize: 40, color: C.white, marginTop: 10, letterSpacing: 4 }}>{cn}</div>
            </div>
          );
        })}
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
  const red =
    (d.kind === "quotes" && d.alert) ||
    d.kind === "wire" ||
    ("color" in d && d.color === C.red) ||
    (d.kind === "headline" && d.tone === "red") ||
    (d.kind === "candles" && (d.brokenFloor || d.pin)) ||
    d.kind === "calendar";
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
  else if (d.kind === "dossier") body = <DossierCard d={d} lt={lt} />;
  else if (d.kind === "clocks") body = <ClocksCard d={d} lt={lt} />;
  else if (d.kind === "band") body = <BandCard d={d} lt={lt} />;
  else if (d.kind === "calendar") body = <CalendarCard d={d} lt={lt} />;
  else if (d.kind === "tape") body = <TapeCard d={d} lt={lt} />;
  else if (d.kind === "gauge") body = <GaugeCard d={d} lt={lt} />;
  else if (d.kind === "timeline") body = <TimelineCard d={d} lt={lt} />;
  else if (d.kind === "pairs") body = <PairsCard d={d} lt={lt} />;
  return (
    <Stage col={col} lt={lt} dir={dir}>
      {body}
    </Stage>
  );
};
