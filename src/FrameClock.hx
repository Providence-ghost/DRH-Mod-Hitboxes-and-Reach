package mods.hitboxes_and_reach;

import openfl.Lib;

/**
 * An animation's time in milliseconds, between its frames too. The game steps animations 24 times a
 * second, which is coarser than the steps of the red warning setting.
 */
class FrameClock {
	public static inline final FRAME_MS = 1000 / 24;

	var frame:Int = -1;
	var since:Int = 0;

	public function new() {}

	/** Call it with the frame the animation is on now. */
	public function ms(now:Int):Float {
		if (now != frame) {
			frame = now;
			since = Lib.getTimer();
		}
		return now * FRAME_MS + Math.min(FRAME_MS, Lib.getTimer() - since);
	}
}
