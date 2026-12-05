import { Composition } from "remotion";
import { BlackWednesday } from "./BlackWednesday";

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="BlackWednesday"
      component={BlackWednesday}
      durationInFrames={240 * 30}
      fps={30}
      width={1920}
      height={1080}
    />
  );
};
