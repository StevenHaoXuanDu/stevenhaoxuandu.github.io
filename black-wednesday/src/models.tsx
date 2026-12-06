import React from "react";
import { C, CN, MONO, SERIF, W, H, rateY, rnd } from "./ui";

/* ------------------------------------------------------------------ */
/* Bank of England: neoclassical portico, Corinthian order             */
/* ------------------------------------------------------------------ */

const Capital: React.FC<{ x: number; y: number; color: string }> = ({ x, y, color }) => (
  <g>
    {/* abacus */}
    <rect x={x - 34} y={y} width={68} height={8} />
    {/* volutes */}
    <path d={`M${x - 30} ${y + 8} q-10 6 -4 16 q6 8 14 2 q4 -6 -2 -9`} />
    <path d={`M${x + 30} ${y + 8} q10 6 4 16 q-6 8 -14 2 q-4 -6 2 -9`} />
    {/* bell with acanthus leaves */}
    <path d={`M${x - 24} ${y + 8} L${x - 20} ${y + 40} L${x + 20} ${y + 40} L${x + 24} ${y + 8}`} />
    {[-14, -5, 5, 14].map((dx, i) => (
      <path key={i} d={`M${x + dx} ${y + 40} q-6 -12 0 -22 q6 10 0 22`} strokeOpacity={0.7} />
    ))}
    <path d={`M${x - 20} ${y + 26} q20 -8 40 0`} strokeOpacity={0.5} />
    <line x1={x - 20} y1={y + 44} x2={x + 20} y2={y + 44} stroke={color} />
  </g>
);

export const Facade: React.FC<{ color?: string; glow?: number }> = ({ color = C.teal, glow = 1 }) => {
  const cols = 8;
  const colX = (i: number) => 150 + i * 128.5;
  const shaftTop = 330;
  const shaftBot = 612;
  return (
    <svg width={1200} height={780} viewBox="0 0 1200 780">
      <defs>
        <linearGradient id="fac-mass" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#0E1B33" />
          <stop offset="1" stopColor="#060B15" />
        </linearGradient>
        <radialGradient id="fac-uplight" cx="0.5" cy="1" r="0.8">
          <stop offset="0" stopColor={color} stopOpacity={0.22 * glow} />
          <stop offset="1" stopColor={color} stopOpacity={0} />
        </radialGradient>
        <linearGradient id="fac-shaft" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#0B1426" />
          <stop offset="0.35" stopColor="#1A2D4A" />
          <stop offset="1" stopColor="#08101E" />
        </linearGradient>
      </defs>
      {/* building mass + uplight */}
      <polygon points="70,236 600,46 1130,236 1130,700 70,700" fill="url(#fac-mass)" />
      <rect x={0} y={300} width={1200} height={480} fill="url(#fac-uplight)" />

      <g fill="none" stroke={color} strokeWidth={1.6} style={{ filter: `drop-shadow(0 0 6px ${color})` }}>
        {/* pediment */}
        <polygon points="70,236 600,40 1130,236" strokeWidth={3} />
        <polygon points="128,224 600,62 1072,224" strokeOpacity={0.7} />
        {/* tympanum medallion */}
        <circle cx={600} cy={160} r={40} />
        <circle cx={600} cy={160} r={32} strokeOpacity={0.6} />
        <text x={600} y={168} textAnchor="middle" fill={color} stroke="none" fontFamily={SERIF} fontSize={22}>
          1694
        </text>
        {[-1, 1].map((s) => (
          <path key={s} d={`M${600 + s * 48} 170 q${s * 60} -10 ${s * 140} 30 q${s * -70} -4 ${s * -140} -14`} strokeOpacity={0.55} />
        ))}
        {/* cornice with dentils */}
        <rect x={52} y={236} width={1096} height={12} strokeWidth={2.4} />
        {new Array(68).fill(0).map((_, i) => (
          <rect key={i} x={60 + i * 16} y={249} width={9} height={8} strokeOpacity={0.6} />
        ))}
        {/* frieze */}
        <rect x={72} y={258} width={1056} height={34} />
        <text x={600} y={283} textAnchor="middle" fill={color} stroke="none" fontFamily={SERIF} fontSize={24} letterSpacing={14}>
          BANK OF ENGLAND
        </text>
        {/* architrave fasciae */}
        <line x1={80} y1={300} x2={1120} y2={300} />
        <line x1={84} y1={308} x2={1116} y2={308} strokeOpacity={0.6} />
        <line x1={88} y1={315} x2={1112} y2={315} strokeOpacity={0.4} />

        {/* rear wall: door + windows between the columns */}
        <path d="M560 612 V480 a40 40 0 0 1 80 0 V612" strokeOpacity={0.55} />
        <line x1={600} y1={440} x2={600} y2={612} strokeOpacity={0.35} />
        {new Array(cols - 1).fill(0).map((_, i) => {
          const x = (colX(i) + colX(i + 1)) / 2;
          if (i === 3) return null;
          return (
            <g key={i} strokeOpacity={0.45}>
              <rect x={x - 22} y={430} width={44} height={86} />
              <line x1={x} y1={430} x2={x} y2={516} />
              <line x1={x - 22} y1={470} x2={x + 22} y2={470} />
              <polygon points={`${x - 30},428 ${x},410 ${x + 30},428`} />
            </g>
          );
        })}

        {/* columns */}
        {new Array(cols).fill(0).map((_, i) => {
          const x = colX(i);
          return (
            <g key={i}>
              <path
                d={`M${x - 20} ${shaftTop} L${x - 23} ${shaftBot} L${x + 23} ${shaftBot} L${x + 20} ${shaftTop} Z`}
                fill="url(#fac-shaft)"
                strokeWidth={2.2}
              />
              {[-12, -6, 0, 6, 12].map((dx) => (
                <line key={dx} x1={x + dx} y1={shaftTop + 8} x2={x + dx * 1.12} y2={shaftBot - 6} strokeOpacity={0.35} />
              ))}
              <Capital x={x} y={shaftTop - 46} color={color} />
              {/* attic base: torus, scotia, plinth */}
              <rect x={x - 27} y={shaftBot} width={54} height={7} rx={3} />
              <rect x={x - 30} y={shaftBot + 9} width={60} height={7} rx={3} />
              <rect x={x - 32} y={shaftBot + 18} width={64} height={12} />
            </g>
          );
        })}

        {/* stylobate + steps */}
        <line x1={60} y1={644} x2={1140} y2={644} strokeWidth={2.4} />
        {[0, 1, 2, 3].map((k) => (
          <rect key={k} x={40 - k * 18} y={648 + k * 18} width={1120 + k * 36} height={18} strokeOpacity={0.8 - k * 0.12} />
        ))}
        {/* rustication joints on the steps */}
        {new Array(30).fill(0).map((_, i) => (
          <line key={i} x1={40 + i * 38 + ((i % 2) * 19)} y1={648} x2={40 + i * 38 + ((i % 2) * 19)} y2={666} strokeOpacity={0.25} />
        ))}
      </g>
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Padlock with metal shading, keyhole and rivets                      */
/* ------------------------------------------------------------------ */

export const Lock: React.FC<{ closed: number; broken?: number; color?: string }> = ({
  closed,
  broken = 0,
  color = C.teal,
}) => {
  // open = shackle lifted; broken = shackle swings open on its left leg and the body cracks
  const lift = (1 - closed) * 70 + broken * 70;
  const rot = broken * -30;
  return (
    <svg width={440} height={640} viewBox="-10 -110 440 640" style={{ overflow: "visible" }}>
      <defs>
        <linearGradient id="lk-shackle" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#5E7186" />
          <stop offset="0.3" stopColor="#E6EEF5" />
          <stop offset="0.55" stopColor="#7D90A4" />
          <stop offset="1" stopColor="#2C3A4A" />
        </linearGradient>
        <linearGradient id="lk-body" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="#1C3150" />
          <stop offset="0.5" stopColor="#0E1B30" />
          <stop offset="1" stopColor="#060C18" />
        </linearGradient>
        <linearGradient id="lk-sheen" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#fff" stopOpacity={0} />
          <stop offset="0.5" stopColor="#fff" stopOpacity={0.12} />
          <stop offset="1" stopColor="#fff" stopOpacity={0} />
        </linearGradient>
      </defs>
      <g style={{ filter: `drop-shadow(0 0 16px ${color})` }}>
        <g transform={`translate(0 ${-lift}) rotate(${rot} 110 236)`}>
          <path d="M110 236 V150 a100 100 0 0 1 200 0 V236" fill="none" stroke="url(#lk-shackle)" strokeWidth={30} strokeLinecap="butt" />
          <path d="M110 236 V150 a100 100 0 0 1 200 0 V236" fill="none" stroke="#fff" strokeOpacity={0.35} strokeWidth={3} transform="translate(-7 0)" />
        </g>
        <rect x={50} y={220} width={320} height={270} rx={30} fill="url(#lk-body)" stroke={color} strokeWidth={5} />
        <rect x={66} y={236} width={288} height={238} rx={20} fill="none" stroke={color} strokeOpacity={0.35} strokeWidth={2} />
        <rect x={70} y={240} width={110} height={230} rx={16} fill="url(#lk-sheen)" />
        {[
          [82, 252],
          [338, 252],
          [82, 458],
          [338, 458],
        ].map(([x, y]) => (
          <g key={`${x}${y}`}>
            <circle cx={x} cy={y} r={7} fill="#2B3D55" stroke={color} strokeOpacity={0.7} />
            <line x1={x - 4} y1={y} x2={x + 4} y2={y} stroke={C.white} strokeOpacity={0.5} />
          </g>
        ))}
        <text x={210} y={370} textAnchor="middle" fill={C.white} fontFamily={SERIF} fontSize={140} fontWeight={900}>
          £
        </text>
        {/* keyhole */}
        <circle cx={210} cy={410} r={13} fill="#03060C" stroke={color} strokeOpacity={0.6} />
        <path d="M203 416 L198 448 H222 L217 416 Z" fill="#03060C" stroke={color} strokeOpacity={0.6} />
        <text x={210} y={472} textAnchor="middle" fill={color} fontFamily={MONO} fontSize={14} letterSpacing={6} opacity={0.8}>
          ERM · 1990
        </text>
        {broken > 0 ? (
          <g opacity={Math.min(1, broken * 2)}>
            <path
              d="M232 222 L214 268 L238 300 L206 352 L226 392"
              fill="none"
              stroke={C.white}
              strokeWidth={4}
              strokeDasharray={420}
              strokeDashoffset={420 * (1 - broken)}
              style={{ filter: `drop-shadow(0 0 8px ${C.white})` }}
            />
            <path d="M214 268 L170 286 M238 300 L290 318 M206 352 L160 380" stroke={C.white} strokeWidth={2} opacity={0.7 * broken} />
            {[0, 1, 2, 3, 4, 5].map((k) => {
              const a = -2.2 + k * 0.55;
              const d = 40 + broken * 160;
              return (
                <rect
                  key={k}
                  x={230 + Math.cos(a) * d}
                  y={226 + Math.sin(a) * d}
                  width={10}
                  height={6}
                  fill={C.white}
                  opacity={1 - broken * 0.8}
                  transform={`rotate(${k * 47 + broken * 300} ${230 + Math.cos(a) * d} ${226 + Math.sin(a) * d})`}
                />
              );
            })}
          </g>
        ) : null}
      </g>
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Balance scale: pedestal, fluted column, chains, dished pans         */
/* ------------------------------------------------------------------ */

const Cube: React.FC<{ x: number; y: number; s: number; color: string; glow?: boolean }> = ({ x, y, s, color, glow }) => {
  // x,y = bottom-centre of the cube's front face
  const d = s * 0.35;
  const front = `${x - s / 2},${y} ${x + s / 2},${y} ${x + s / 2},${y - s} ${x - s / 2},${y - s}`;
  const top = `${x - s / 2},${y - s} ${x + s / 2},${y - s} ${x + s / 2 + d},${y - s - d * 0.6} ${x - s / 2 + d},${y - s - d * 0.6}`;
  const side = `${x + s / 2},${y} ${x + s / 2 + d},${y - d * 0.6} ${x + s / 2 + d},${y - s - d * 0.6} ${x + s / 2},${y - s}`;
  return (
    <g style={glow ? { filter: `drop-shadow(0 0 26px ${color})` } : undefined}>
      <polygon points={front} fill={color} />
      <polygon points={top} fill={color} opacity={0.75} style={{ mixBlendMode: "screen" }} />
      <polygon points={top} fill="#fff" opacity={0.25} />
      <polygon points={side} fill={color} />
      <polygon points={side} fill="#000" opacity={0.35} />
      <polyline points={front} fill="none" stroke="#fff" strokeOpacity={0.25} />
    </g>
  );
};

export const Scale: React.FC<{ tilt: number; rightBlock: number; leftLabel: string; rightLabel: string }> = ({
  tilt,
  rightBlock,
  leftLabel,
  rightLabel,
}) => {
  const cx = 960;
  const cy = 330;
  const arm = 520;
  const rad = (tilt * Math.PI) / 180;
  const lx = cx - arm * Math.cos(rad);
  const ly = cy - arm * Math.sin(rad);
  const rx = cx + arm * Math.cos(rad);
  const ry = cy + arm * Math.sin(rad);
  const chain = (x0: number, y0: number, x1: number, y1: number, key: string) => {
    const n = 14;
    return (
      <g key={key}>
        {new Array(n).fill(0).map((_, i) => {
          const p = (i + 0.5) / n;
          const x = x0 + (x1 - x0) * p;
          const y = y0 + (y1 - y0) * p;
          const ang = (Math.atan2(y1 - y0, x1 - x0) * 180) / Math.PI;
          return (
            <ellipse
              key={i}
              cx={x}
              cy={y}
              rx={9}
              ry={4}
              transform={`rotate(${ang + (i % 2 ? 90 : 0)} ${x} ${y})`}
              fill="none"
              stroke={C.teal}
              strokeWidth={1.8}
              strokeOpacity={i % 2 ? 0.6 : 1}
            />
          );
        })}
      </g>
    );
  };
  const pan = (x: number, y: number, key: string) => (
    <g key={key}>
      <circle cx={x} cy={y} r={9} fill="none" stroke={C.teal} strokeWidth={3} />
      {chain(x, y + 6, x - 140, y + 224, `${key}a`)}
      {chain(x, y + 6, x + 140, y + 224, `${key}b`)}
      {chain(x, y + 6, x, y + 214, `${key}c`)}
      <ellipse cx={x} cy={y + 226} rx={170} ry={20} fill="url(#sc-pan)" stroke={C.teal} strokeWidth={3} />
      <path d={`M${x - 170} ${y + 226} Q${x} ${y + 300} ${x + 170} ${y + 226}`} fill="url(#sc-pan)" stroke={C.teal} strokeWidth={3} />
      <ellipse cx={x} cy={y + 226} rx={150} ry={13} fill="none" stroke={C.white} strokeOpacity={0.2} />
    </g>
  );
  const big = 60 + rightBlock * 160;
  return (
    <svg width={W} height={H} style={{ position: "absolute" }}>
      <defs>
        <linearGradient id="sc-metal" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#0C1A2E" />
          <stop offset="0.4" stopColor="#24476B" />
          <stop offset="1" stopColor="#081221" />
        </linearGradient>
        <linearGradient id="sc-pan" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#1D3657" />
          <stop offset="1" stopColor="#070E1A" />
        </linearGradient>
      </defs>
      <g style={{ filter: `drop-shadow(0 0 8px ${C.teal})` }}>
        {/* pedestal */}
        <rect x={cx - 170} y={930} width={340} height={26} fill="url(#sc-metal)" stroke={C.teal} strokeWidth={2} />
        <rect x={cx - 130} y={900} width={260} height={30} fill="url(#sc-metal)" stroke={C.teal} strokeWidth={2} />
        <path d={`M${cx - 70} 900 Q${cx} 850 ${cx + 70} 900 Z`} fill="url(#sc-metal)" stroke={C.teal} strokeWidth={2} />
        {/* fluted column */}
        <rect x={cx - 16} y={cy + 20} width={32} height={850 - cy} fill="url(#sc-metal)" stroke={C.teal} strokeWidth={2} />
        {[-8, 0, 8].map((dx) => (
          <line key={dx} x1={cx + dx} y1={cy + 30} x2={cx + dx} y2={860} stroke={C.teal} strokeOpacity={0.35} />
        ))}
        {[cy + 60, 600, 840].map((y) => (
          <rect key={y} x={cx - 24} y={y} width={48} height={10} rx={4} fill="#0C1A2E" stroke={C.teal} strokeWidth={1.5} />
        ))}
        {/* beam */}
        <g transform={`rotate(${tilt} ${cx} ${cy})`}>
          <path
            d={`M${cx - arm} ${cy - 5} L${cx - 40} ${cy - 12} L${cx + 40} ${cy - 12} L${cx + arm} ${cy - 5} L${cx + arm} ${cy + 5} L${cx + 40} ${cy + 12} L${cx - 40} ${cy + 12} L${cx - arm} ${cy + 5} Z`}
            fill="url(#sc-metal)"
            stroke={C.teal}
            strokeWidth={2.5}
          />
          <circle cx={cx - arm} cy={cy} r={12} fill="#0C1A2E" stroke={C.teal} strokeWidth={2.5} />
          <circle cx={cx + arm} cy={cy} r={12} fill="#0C1A2E" stroke={C.teal} strokeWidth={2.5} />
          {/* pointer needle */}
          <polygon points={`${cx - 6},${cy} ${cx + 6},${cy} ${cx},${cy - 150}`} fill={C.teal} opacity={0.9} />
        </g>
        {/* pivot + finial */}
        <polygon points={`${cx - 26},${cy + 26} ${cx + 26},${cy + 26} ${cx},${cy - 8}`} fill="#0C1A2E" stroke={C.teal} strokeWidth={2} />
        <circle cx={cx} cy={cy} r={10} fill={C.teal} />
        {/* arc gauge behind the needle */}
        <path d={`M${cx - 110} ${cy - 110} A155 155 0 0 1 ${cx + 110} ${cy - 110}`} fill="none" stroke={C.teal} strokeOpacity={0.5} strokeWidth={2} />
        {new Array(11).fill(0).map((_, i) => {
          const a = (-135 + i * 9) * (Math.PI / 180);
          return (
            <line
              key={i}
              x1={cx + Math.cos(a) * 150}
              y1={cy + Math.sin(a) * 150}
              x2={cx + Math.cos(a) * (i % 5 === 0 ? 170 : 162)}
              y2={cy + Math.sin(a) * (i % 5 === 0 ? 170 : 162)}
              stroke={C.teal}
              strokeOpacity={0.6}
            />
          );
        })}
        {pan(lx, ly, "L")}
        {pan(rx, ry, "R")}
      </g>
      <Cube x={lx - 8} y={ly + 232} s={62} color="#C9D4DF" />
      <text x={lx} y={ly + 350} fill={C.white} fontFamily={CN} fontSize={40} textAnchor="middle">
        {leftLabel}
      </text>
      {rightBlock > 0 ? (
        <>
          <Cube x={rx - 20} y={ry + 236} s={big} color={C.red} glow />
          <text x={rx} y={ry + 350} fill={C.red} fontFamily={CN} fontSize={40} textAnchor="middle">
            {rightLabel}
          </text>
        </>
      ) : null}
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* £1 coin with reeded edge, spinning                                  */
/* ------------------------------------------------------------------ */

export const Coin: React.FC<{ angle: number }> = ({ angle }) => {
  const sx = Math.cos(angle);
  const face = Math.abs(sx);
  const edgeW = 22 * Math.sqrt(1 - face * face) + 2;
  return (
    <svg width={520} height={520} viewBox="-260 -260 520 520">
      <defs>
        <radialGradient id="coin-face" cx="0.35" cy="0.3" r="0.9">
          <stop offset="0" stopColor="#FFF1C2" />
          <stop offset="0.45" stopColor="#D4B568" />
          <stop offset="1" stopColor="#6E5422" />
        </radialGradient>
        <linearGradient id="coin-edge" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#5C4719" />
          <stop offset="0.5" stopColor="#C9A953" />
          <stop offset="1" stopColor="#4A3812" />
        </linearGradient>
      </defs>
      <g style={{ filter: "drop-shadow(0 0 24px rgba(233,217,166,0.45))" }}>
        {/* edge (thickness) */}
        <rect x={-edgeW / 2 + sx * 0} y={-190} width={edgeW} height={380} rx={edgeW / 2} fill="url(#coin-edge)" />
        {new Array(40).fill(0).map((_, i) => (
          <line key={i} x1={-edgeW / 2} x2={edgeW / 2} y1={-185 + i * 9.4} y2={-185 + i * 9.4} stroke="#3B2C0C" strokeOpacity={0.5} />
        ))}
        <g transform={`scale(${Math.max(face, 0.02)} 1)`}>
          <circle r={190} fill="url(#coin-face)" />
          {new Array(120).fill(0).map((_, i) => {
            const a = (i / 120) * Math.PI * 2;
            return (
              <line
                key={i}
                x1={Math.cos(a) * 182}
                y1={Math.sin(a) * 182}
                x2={Math.cos(a) * 190}
                y2={Math.sin(a) * 190}
                stroke="#5C4719"
                strokeWidth={2}
              />
            );
          })}
          <circle r={160} fill="none" stroke="#8A6C2C" strokeWidth={3} />
          <circle r={150} fill="none" stroke="#FFF1C2" strokeOpacity={0.35} strokeWidth={1.5} />
          <text y={-112} textAnchor="middle" fill="#6E5422" fontFamily={SERIF} fontSize={20} letterSpacing={6}>
            ONE POUND
          </text>
          <text y={130} textAnchor="middle" fill="#6E5422" fontFamily={SERIF} fontSize={22} letterSpacing={6}>
            1992
          </text>
          <text y={55} textAnchor="middle" fill="#5A431A" fontFamily={SERIF} fontSize={170} fontWeight={900} opacity={sx > 0 ? 1 : 0}>
            £
          </text>
          <text y={50} textAnchor="middle" fill="#5A431A" fontFamily={SERIF} fontSize={80} fontWeight={700} opacity={sx > 0 ? 0 : 1}>
            ER
          </text>
        </g>
      </g>
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Revolver cylinder (empty chambers)                                  */
/* ------------------------------------------------------------------ */

export const Cylinder: React.FC<{ lit: number }> = ({ lit }) => (
  <svg width={640} height={640} viewBox="-320 -320 640 640">
    <defs>
      <radialGradient id="cyl-steel" cx="0.4" cy="0.35" r="0.8">
        <stop offset="0" stopColor="#3A4B60" />
        <stop offset="0.6" stopColor="#141C28" />
        <stop offset="1" stopColor="#070A10" />
      </radialGradient>
      <radialGradient id="cyl-hole" cx="0.5" cy="0.5" r="0.5">
        <stop offset="0.7" stopColor="#000" />
        <stop offset="1" stopColor="#1C2533" />
      </radialGradient>
    </defs>
    <g style={{ filter: "drop-shadow(0 0 18px rgba(221,230,238,0.25))" }}>
      <circle r={270} fill="url(#cyl-steel)" stroke={C.white} strokeOpacity={0.6} strokeWidth={4} />
      {/* flutes between the chambers */}
      {new Array(6).fill(0).map((_, i) => {
        const a = (i / 6) * Math.PI * 2 - Math.PI / 2 + Math.PI / 6;
        return (
          <ellipse
            key={i}
            cx={Math.cos(a) * 250}
            cy={Math.sin(a) * 250}
            rx={46}
            ry={22}
            transform={`rotate(${(a * 180) / Math.PI + 90} ${Math.cos(a) * 250} ${Math.sin(a) * 250})`}
            fill="#05070B"
            stroke={C.white}
            strokeOpacity={0.3}
          />
        );
      })}
      {new Array(6).fill(0).map((_, i) => {
        const a = (i / 6) * Math.PI * 2 - Math.PI / 2;
        const x = Math.cos(a) * 160;
        const y = Math.sin(a) * 160;
        const on = lit === i;
        return (
          <g key={i}>
            <circle cx={x} cy={y} r={64} fill="#0C1119" stroke={on ? C.red : C.white} strokeOpacity={on ? 1 : 0.55} strokeWidth={on ? 8 : 3} style={on ? { filter: `drop-shadow(0 0 18px ${C.red})` } : undefined} />
            <circle cx={x} cy={y} r={48} fill="url(#cyl-hole)" />
            {/* rifling hint */}
            {new Array(6).fill(0).map((__, k) => {
              const b = (k / 6) * Math.PI * 2;
              return <line key={k} x1={x + Math.cos(b) * 30} y1={y + Math.sin(b) * 30} x2={x + Math.cos(b + 0.4) * 46} y2={y + Math.sin(b + 0.4) * 46} stroke="#2A3646" strokeWidth={2} />;
            })}
          </g>
        );
      })}
      <circle r={34} fill="#1B2533" stroke={C.white} strokeOpacity={0.7} strokeWidth={3} />
      <polygon points="0,-16 14,-8 14,8 0,16 -14,8 -14,-8" fill="#0A0E15" stroke={C.white} strokeOpacity={0.5} />
    </g>
  </svg>
);

/* ------------------------------------------------------------------ */
/* Telephone handset slamming down, with coiled cord                   */
/* ------------------------------------------------------------------ */

export const Handset: React.FC = () => {
  const cord: string[] = [];
  for (let i = 0; i <= 160; i++) {
    const p = i / 160;
    const x = 668 + p * 50 + Math.sin(p * Math.PI * 22) * 14 * Math.min(1, p * 8);
    const y = 256 + p * 350 + Math.cos(p * Math.PI * 22) * 14 * Math.min(1, p * 8);
    cord.push(`${x},${y}`);
  }
  return (
    <svg width={760} height={620} viewBox="0 0 760 620">
      <defs>
        <linearGradient id="hs-body" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#2A3445" />
          <stop offset="1" stopColor="#080B12" />
        </linearGradient>
      </defs>
      <polyline points={cord.join(" ")} fill="none" stroke="#596579" strokeWidth={5} />
      <g transform="rotate(-18 380 260)" style={{ filter: `drop-shadow(0 0 22px ${C.redGlow})` }}>
        <path
          d="M90 210 q-40 0 -40 50 v40 q0 40 50 40 h70 q30 0 34 -30 l6 -30 h340 l6 30 q4 30 34 30 h70 q50 0 50 -40 v-40 q0 -50 -40 -50 q-30 -40 -120 -40 h-340 q-90 0 -120 40 Z"
          fill="url(#hs-body)"
          stroke={C.white}
          strokeOpacity={0.6}
          strokeWidth={3}
        />
        {[0, 1, 2].map((r) =>
          [0, 1, 2, 3].map((c) => <circle key={`${r}${c}`} cx={92 + c * 22} cy={258 + r * 22} r={4} fill="#03050A" />),
        )}
        {[0, 1, 2].map((r) =>
          [0, 1, 2, 3].map((c) => <circle key={`m${r}${c}`} cx={604 + c * 22} cy={258 + r * 22} r={4} fill="#03050A" />),
        )}
        <path d="M230 186 h300" stroke="#fff" strokeOpacity={0.25} strokeWidth={4} strokeLinecap="round" />
      </g>
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Detailed procedural skyline                                         */
/* ------------------------------------------------------------------ */

export const SkylineDetailed: React.FC<{
  seed: string;
  t: number;
  tint?: string;
  baseY?: number;
}> = ({ seed, t, tint = C.teal, baseY = H }) => {
  const els: React.ReactNode[] = [];
  const far: React.ReactNode[] = [];
  // far layer: hazy silhouettes
  let fx = -60;
  let j = 0;
  while (fx < W + 60) {
    const w = 60 + rnd(`${seed}fw${j}`) * 120;
    const h = 260 + rnd(`${seed}fh${j}`) * 380;
    far.push(<rect key={`f${j}`} x={fx} y={baseY - h - 40} width={w - 4} height={h + 40} fill="#0C1626" />);
    fx += w;
    j++;
  }
  let x = -40;
  let i = 0;
  while (x < W + 40) {
    const k = `${seed}${i}`;
    const w = 90 + rnd(`${k}w`) * 150;
    const h = 220 + rnd(`${k}h`) ** 1.5 * 600;
    const top = baseY - h;
    const setback = rnd(`${k}s`) > 0.55;
    const sbW = w * (0.55 + rnd(`${k}sw`) * 0.2);
    const sbH = 40 + rnd(`${k}sh`) * 90;
    els.push(
      <g key={`b${i}`}>
        <rect x={x} y={top} width={w - 6} height={h} fill="#070B12" />
        <line x1={x} y1={top} x2={x + w - 6} y2={top} stroke={tint} strokeOpacity={0.35} />
        <line x1={x + w - 6} y1={top} x2={x + w - 6} y2={baseY} stroke={tint} strokeOpacity={0.12} />
        {setback ? (
          <>
            <rect x={x + (w - sbW) / 2} y={top - sbH} width={sbW - 6} height={sbH} fill="#070B12" />
            <line x1={x + (w - sbW) / 2} y1={top - sbH} x2={x + (w + sbW) / 2 - 6} y2={top - sbH} stroke={tint} strokeOpacity={0.35} />
          </>
        ) : null}
      </g>,
    );
    const roofY = setback ? top - sbH : top;
    // antenna with blinking aviation light
    if (rnd(`${k}a`) > 0.6) {
      const ax = x + w / 2 - 3;
      const ah = 40 + rnd(`${k}ah`) * 90;
      const on = Math.sin(t * 3 + rnd(`${k}ph`) * 6) > 0.6;
      els.push(
        <g key={`a${i}`}>
          <line x1={ax} y1={roofY} x2={ax} y2={roofY - ah} stroke="#4A5668" strokeWidth={2} />
          <line x1={ax - 10} y1={roofY - ah * 0.6} x2={ax + 10} y2={roofY - ah * 0.6} stroke="#4A5668" strokeWidth={1.5} />
          <circle cx={ax} cy={roofY - ah} r={on ? 4 : 2.5} fill={C.red} opacity={on ? 1 : 0.35} style={on ? { filter: `drop-shadow(0 0 8px ${C.red})` } : undefined} />
        </g>,
      );
    } else if (rnd(`${k}wt`) > 0.7) {
      // water tank
      const wx = x + 14 + rnd(`${k}wx`) * (w - 60);
      els.push(
        <g key={`w${i}`} fill="#0A0F18" stroke={tint} strokeOpacity={0.3}>
          <line x1={wx + 4} y1={roofY} x2={wx + 4} y2={roofY - 18} />
          <line x1={wx + 26} y1={roofY} x2={wx + 26} y2={roofY - 18} />
          <rect x={wx} y={roofY - 46} width={30} height={28} />
          <polygon points={`${wx - 2},${roofY - 46} ${wx + 15},${roofY - 60} ${wx + 32},${roofY - 46}`} />
        </g>,
      );
    }
    // windows grid with mullions
    const cols = Math.floor((w - 24) / 18);
    const rows = Math.floor((h - 30) / 24);
    const density = 0.12 + rnd(`${k}d`) * 0.3;
    for (let c = 0; c < cols; c++) {
      for (let r = 0; r < rows; r++) {
        const kk = `${k}-${c}-${r}`;
        if (rnd(kk) > density) continue;
        const warm = rnd(`${kk}c`) > 0.8;
        const flick = rnd(`${kk}f`) > 0.985 ? (Math.sin(t * 7 + rnd(kk) * 20) > 0 ? 1 : 0.15) : 1;
        els.push(
          <rect
            key={kk}
            x={x + 12 + c * 18}
            y={top + 16 + r * 24}
            width={8}
            height={12}
            fill={warm ? "#E9D9A6" : tint}
            opacity={(0.2 + rnd(`${kk}o`) * 0.55) * flick}
          />,
        );
      }
    }
    x += w;
    i++;
  }
  return (
    <svg width={W} height={H} style={{ position: "absolute" }}>
      <defs>
        <linearGradient id={`haze-${seed}`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={C.bg} stopOpacity={0} />
          <stop offset="1" stopColor="#1B3354" stopOpacity={0.55} />
        </linearGradient>
      </defs>
      {far}
      <rect x={0} y={baseY - 700} width={W} height={700} fill={`url(#haze-${seed})`} />
      {els}
      <rect x={0} y={baseY - 160} width={W} height={160} fill={`url(#haze-${seed})`} opacity={0.6} />
    </svg>
  );
};

/* ------------------------------------------------------------------ */
/* Axis helpers for charts                                             */
/* ------------------------------------------------------------------ */

export const YAxis: React.FC<{
  x: number;
  top: number;
  bottom: number;
  lo: number;
  hi: number;
  step: number;
  opacity?: number;
}> = ({ x, top, bottom, lo, hi, step, opacity = 1 }) => {
  const ticks: number[] = [];
  for (let v = Math.ceil(lo / step) * step; v <= hi + 1e-9; v += step) ticks.push(Number(v.toFixed(3)));
  return (
    <g opacity={opacity}>
      <line x1={x} y1={top} x2={x} y2={bottom} stroke={C.white} strokeOpacity={0.25} />
      {ticks.map((v) => {
        const y = rateY(v, top, bottom, lo, hi);
        return (
          <g key={v}>
            <line x1={x - 8} y1={y} x2={x} y2={y} stroke={C.white} strokeOpacity={0.4} />
            <text x={x - 16} y={y + 7} fill={C.dim} fontFamily={MONO} fontSize={20} textAnchor="end">
              {v.toFixed(2)}
            </text>
          </g>
        );
      })}
    </g>
  );
};


/* ------------------------------------------------------------------ */
/* Brandenburg Gate: six Doric columns, attic, simplified quadriga      */
/* ------------------------------------------------------------------ */

export const BrandenburgGate: React.FC<{ color?: string; glow?: number }> = ({ color = GOLD_LIGHT, glow = 1 }) => {
  const cols = [190, 350, 520, 780, 950, 1110];
  const shaftTop = 300;
  const shaftBot = 520;
  const dx = 16;
  const dy = -10;
  return (
    <svg width={1300} height={600} viewBox="0 -40 1300 640">
      <defs>
        <linearGradient id="bg-stone" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#1C2436" />
          <stop offset="1" stopColor="#0A0F1A" />
        </linearGradient>
        <linearGradient id="bg-col" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#0C1220" />
          <stop offset="0.4" stopColor="#2A3550" />
          <stop offset="1" stopColor="#0A0F1A" />
        </linearGradient>
        <radialGradient id="bg-up" cx="0.5" cy="1" r="0.75">
          <stop offset="0" stopColor={color} stopOpacity={0.28 * glow} />
          <stop offset="1" stopColor={color} stopOpacity={0} />
        </radialGradient>
      </defs>
      <rect x={0} y={0} width={1300} height={600} fill="url(#bg-up)" />
      {/* side guardhouses */}
      {[60, 1150].map((x) => (
        <g key={x}>
          <polygon points={`${x},${shaftTop + 30} ${x + 90},${shaftTop + 30} ${x + 90 + dx},${shaftTop + 30 + dy} ${x + dx},${shaftTop + 30 + dy}`} fill="#2A3550" />
          <rect x={x} y={shaftTop + 30} width={90} height={shaftBot - shaftTop - 30} fill="url(#bg-stone)" stroke={color} strokeOpacity={0.3} />
        </g>
      ))}
      {/* platform */}
      <polygon points={`120,${shaftBot} 1180,${shaftBot} ${1180 + dx},${shaftBot + dy} ${120 + dx},${shaftBot + dy}`} fill="#26304A" />
      <rect x={120} y={shaftBot} width={1060} height={34} fill="url(#bg-stone)" stroke={color} strokeOpacity={0.35} />
      {/* columns */}
      {cols.map((x) => (
        <g key={x}>
          <rect x={x - 28} y={shaftTop} width={56} height={shaftBot - shaftTop} fill="url(#bg-col)" />
          <rect x={x + 28} y={shaftTop} width={10} height={shaftBot - shaftTop} fill="#070B13" />
          {[-14, 0, 14].map((f) => (
            <line key={f} x1={x + f} x2={x + f} y1={shaftTop + 6} y2={shaftBot - 4} stroke={color} strokeOpacity={0.18} />
          ))}
          <rect x={x - 36} y={shaftTop - 14} width={72} height={14} fill="#26304A" stroke={color} strokeOpacity={0.35} />
          <rect x={x - 34} y={shaftBot - 10} width={68} height={10} fill="#1A2236" />
        </g>
      ))}
      {/* entablature with triglyphs */}
      <polygon points={`140,${shaftTop - 64} 1160,${shaftTop - 64} ${1160 + dx},${shaftTop - 64 + dy} ${140 + dx},${shaftTop - 64 + dy}`} fill="#2C3854" />
      <rect x={140} y={shaftTop - 64} width={1020} height={50} fill="url(#bg-stone)" stroke={color} strokeOpacity={0.5} />
      {new Array(34).fill(0).map((_, i) => (
        <rect key={i} x={156 + i * 29.6} y={shaftTop - 56} width={10} height={34} fill={color} opacity={0.16} />
      ))}
      {/* attic */}
      <polygon points={`330,${shaftTop - 134} 970,${shaftTop - 134} ${970 + dx},${shaftTop - 134 + dy} ${330 + dx},${shaftTop - 134 + dy}`} fill="#2C3854" />
      <rect x={330} y={shaftTop - 134} width={640} height={70} fill="url(#bg-stone)" stroke={color} strokeOpacity={0.5} />
      <rect x={400} y={shaftTop - 120} width={500} height={40} fill="none" stroke={color} strokeOpacity={0.25} />
      {/* quadriga: four horses, chariot, figure with staff */}
      <g transform={`translate(650 ${shaftTop - 134})`} fill="#0A0F1A" stroke={color} strokeOpacity={0.7} strokeWidth={2}>
        {[-75, -25, 25, 75].map((hx, i) => (
          <g key={hx} transform={`translate(${hx} 0)`}>
            <ellipse cx={0} cy={-38} rx={30} ry={14} />
            <path d={`M${i < 2 ? -22 : 22} -46 Q${i < 2 ? -36 : 36} -70 ${i < 2 ? -30 : 30} -82 L${i < 2 ? -20 : 20} -78 Q${i < 2 ? -22 : 22} -62 ${i < 2 ? -12 : 12} -48 Z`} />
            <line x1={-16} x2={-20} y1={-26} y2={0} />
            <line x1={16} x2={20} y1={-26} y2={0} />
          </g>
        ))}
        <path d="M-30 -30 L30 -30 L22 -6 L-22 -6 Z" />
        <path d="M-10 -30 L10 -30 L6 -90 L-6 -90 Z" />
        <circle cx={0} cy={-100} r={9} />
        <line x1={14} y1={-96} x2={26} y2={-160} strokeWidth={3} />
        <circle cx={27} cy={-168} r={9} fill="none" />
      </g>
    </svg>
  );
};

const GOLD_LIGHT = "#E9D9A6";

/* ------------------------------------------------------------------ */
/* No. 10 door: glossy black door, fanlight, lamp, brick surround       */
/* ------------------------------------------------------------------ */

export const Door10: React.FC<{ glow?: number }> = ({ glow = 1 }) => (
  <svg width={300} height={470} viewBox="0 0 300 470">
    <defs>
      <linearGradient id="d10-door" x1="0" y1="0" x2="1" y2="0">
        <stop offset="0" stopColor="#05070B" />
        <stop offset="0.45" stopColor="#1B222E" />
        <stop offset="1" stopColor="#05070B" />
      </linearGradient>
      <radialGradient id="d10-lamp" cx="0.5" cy="0.5" r="0.5">
        <stop offset="0" stopColor="#FFE7A8" stopOpacity={0.9 * glow} />
        <stop offset="1" stopColor="#FFE7A8" stopOpacity={0} />
      </radialGradient>
    </defs>
    {/* brick surround */}
    <rect x={0} y={0} width={300} height={470} fill="#0B0F17" />
    {new Array(24).fill(0).map((_, r) =>
      new Array(7).fill(0).map((__, c) => (
        <rect key={`${r}-${c}`} x={(r % 2 ? -22 : 0) + c * 46} y={r * 20} width={44} height={18} fill="#161C28" opacity={0.7} />
      )),
    )}
    {/* lamp */}
    <circle cx={150} cy={34} r={40} fill="url(#d10-lamp)" />
    <path d="M136 18 L164 18 L160 50 L140 50 Z" fill="#0A0D12" stroke="#C9B37A" strokeWidth={2} />
    <rect x={144} y={26} width={12} height={18} fill="#FFE7A8" opacity={0.85 * glow} />
    {/* frame + fanlight */}
    <path d="M58 460 L58 150 A92 92 0 0 1 242 150 L242 460" fill="#D8D4C8" />
    <path d="M72 150 A78 78 0 0 1 228 150 Z" fill="#141A24" />
    {new Array(9).fill(0).map((_, i) => {
      const a = Math.PI + (i / 8) * Math.PI;
      return <line key={i} x1={150} y1={150} x2={150 + Math.cos(a) * 76} y2={150 + Math.sin(a) * 76} stroke="#D8D4C8" strokeWidth={2} />;
    })}
    {/* door */}
    <rect x={76} y={158} width={148} height={302} fill="url(#d10-door)" />
    {[0, 1, 2].map((r) =>
      [0, 1].map((c) => <rect key={`${r}${c}`} x={88 + c * 66} y={172 + r * 96} width={56} height={80} fill="none" stroke="#2C3646" strokeWidth={3} />),
    )}
    <text x={150} y={226} textAnchor="middle" fill="#E8E4D8" fontFamily="Georgia, serif" fontSize={34} fontWeight={700}>
      10
    </text>
    <circle cx={150} cy={300} r={13} fill="none" stroke="#C9B37A" strokeWidth={3} />
    <rect x={128} y={340} width={44} height={8} fill="#C9B37A" />
    {/* steps */}
    <rect x={40} y={460} width={220} height={10} fill="#2A303C" />
  </svg>
);

/* ------------------------------------------------------------------ */
/* Wireframe globe with a great-circle link                            */
/* ------------------------------------------------------------------ */

type V3 = [number, number, number];
const toV = (lat: number, lon: number): V3 => {
  const p = (lat * Math.PI) / 180;
  const l = (lon * Math.PI) / 180;
  return [Math.cos(p) * Math.cos(l), Math.cos(p) * Math.sin(l), Math.sin(p)];
};

export const Globe: React.FC<{
  t: number;
  r?: number;
  lon0?: number;
  lat0?: number;
  arc: number;
  from: [number, number, string];
  to?: [number, number, string];
  color?: string;
  spin?: number;
  hot?: boolean;
}> = ({ t, r = 320, lon0 = -38, lat0 = 24, arc, from, to, color = C.teal, spin = 2.5, hot }) => {
  const L0 = ((lon0 + t * spin) * Math.PI) / 180;
  const P0 = (lat0 * Math.PI) / 180;
  const cx = r + 40;
  const cy = r + 40;
  const proj = (v: V3) => {
    const x1 = v[0] * Math.cos(-L0) - v[1] * Math.sin(-L0);
    const y1 = v[0] * Math.sin(-L0) + v[1] * Math.cos(-L0);
    const z1 = v[2];
    const depth = x1 * Math.cos(P0) + z1 * Math.sin(P0);
    const up = -x1 * Math.sin(P0) + z1 * Math.cos(P0);
    return { x: cx + r * y1, y: cy - r * up, front: depth > 0 };
  };
  const lines: { d: string; front: boolean }[] = [];
  const addPath = (pts: V3[]) => {
    let cur = "";
    let curFront: boolean | null = null;
    for (const v of pts) {
      const p = proj(v);
      if (curFront === null || p.front !== curFront) {
        if (cur) lines.push({ d: cur, front: !!curFront });
        cur = `M${p.x.toFixed(1)} ${p.y.toFixed(1)}`;
        curFront = p.front;
      } else cur += ` L${p.x.toFixed(1)} ${p.y.toFixed(1)}`;
    }
    if (cur) lines.push({ d: cur, front: !!curFront });
  };
  for (let lon = -180; lon < 180; lon += 20) {
    const pts: V3[] = [];
    for (let lat = -90; lat <= 90; lat += 6) pts.push(toV(lat, lon));
    addPath(pts);
  }
  for (let lat = -60; lat <= 60; lat += 20) {
    const pts: V3[] = [];
    for (let lon = -180; lon <= 180; lon += 6) pts.push(toV(lat, lon));
    addPath(pts);
  }
  // great-circle arc, lifted off the surface
  const a = toV(from[0], from[1]);
  const b = to ? toV(to[0], to[1]) : toV(from[0] + 0.01, from[1] + 0.01);
  const om = Math.acos(Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2]));
  const slerp = (s: number): V3 => {
    const k1 = Math.sin((1 - s) * om) / Math.sin(om);
    const k2 = Math.sin(s * om) / Math.sin(om);
    const lift = 1 + 0.22 * Math.sin(Math.PI * s);
    return [(a[0] * k1 + b[0] * k2) * lift, (a[1] * k1 + b[1] * k2) * lift, (a[2] * k1 + b[2] * k2) * lift];
  };
  const arcPts: string[] = [];
  const N = 60;
  for (let i = 0; i <= Math.round(N * arc); i++) {
    const p = proj(slerp(i / N));
    arcPts.push(`${p.x.toFixed(1)},${p.y.toFixed(1)}`);
  }
  const pulseS = arc >= 1 ? (t * 0.45) % 1 : arc;
  const pulse = proj(slerp(pulseS));
  const mark = (m: [number, number, string]) => {
    const p = proj(toV(m[0], m[1]));
    const mc = hot ? C.red : color;
    return (
      <g key={m[2]} opacity={p.front ? 1 : 0.25}>
        <circle cx={p.x} cy={p.y} r={hot ? 11 : 7} fill={C.white} style={{ filter: `drop-shadow(0 0 ${hot ? 16 : 8}px ${mc})` }} />
        <circle cx={p.x} cy={p.y} r={(hot ? 26 : 14) + 6 * Math.sin(t * 4)} fill="none" stroke={mc} strokeOpacity={0.7} strokeWidth={hot ? 3 : 1} />
        <text x={p.x + 18} y={p.y - 14} fill={C.white} fontFamily={MONO} fontSize={22} letterSpacing={4}>
          {m[2]}
        </text>
      </g>
    );
  };
  return (
    <svg width={2 * r + 80} height={2 * r + 80} style={{ overflow: "visible" }}>
      <defs>
        <radialGradient id="gl-body" cx="0.38" cy="0.32" r="0.75">
          <stop offset="0" stopColor="#16304A" />
          <stop offset="0.7" stopColor="#081322" />
          <stop offset="1" stopColor="#05090F" />
        </radialGradient>
        <radialGradient id="gl-rim" cx="0.5" cy="0.5" r="0.5">
          <stop offset="0.86" stopColor={color} stopOpacity={0} />
          <stop offset="1" stopColor={color} stopOpacity={0.35} />
        </radialGradient>
      </defs>
      <circle cx={cx} cy={cy} r={r + 26} fill="none" stroke={color} strokeOpacity={0.1} strokeWidth={30} />
      <circle cx={cx} cy={cy} r={r} fill="url(#gl-body)" />
      {lines.map((l, i) => (
        <path key={i} d={l.d} fill="none" stroke={color} strokeOpacity={l.front ? 0.38 : 0.07} strokeWidth={l.front ? 1.6 : 1} />
      ))}
      <circle cx={cx} cy={cy} r={r} fill="url(#gl-rim)" stroke={color} strokeOpacity={0.6} strokeWidth={2} />
      {to && arcPts.length > 1 ? (
        <polyline points={arcPts.join(" ")} fill="none" stroke={C.red} strokeWidth={4} style={{ filter: `drop-shadow(0 0 10px ${C.red})` }} />
      ) : null}
      {to && arc > 0 ? <circle cx={pulse.x} cy={pulse.y} r={8} fill="#fff" style={{ filter: `drop-shadow(0 0 12px ${C.red})` }} /> : null}
      {mark(from)}
      {to ? mark(to) : null}
    </svg>
  );
};
