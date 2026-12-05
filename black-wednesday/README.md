# Black Wednesday: Breaking 2.778 (Remotion)

A 4-minute motion-graphics documentary about Black Wednesday, 1992 (1920×1080, 30fps).

```bash
npm i
python3 scripts/make_audio.py public/soundtrack.wav   # Generate original soundtrack and SFX (requires numpy + scipy)
npx remotion studio                                    # Preview
npx remotion render BlackWednesday out/black-wednesday.mp4
```

- `src/data.ts`: shot timings, captions, £/DM keyframes
- `src/shots.tsx`: 27 shots
- `src/BlackWednesday.tsx`: main composition (HUD, captions, shake, grain, audio)
