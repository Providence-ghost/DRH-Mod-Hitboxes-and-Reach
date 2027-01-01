package mods.hitboxes_and_reach;

import actor.stateMachine.ActorDefaultState;
import actor.stateMachine.subStateMachine.ActorChoreographySubState;
import combat.attack.ScriptTimeline;
import distributedObjects.NPCGameObject;
import gameMasterDictionary.GMAttack;
import openfl.display.Shape;
import openfl.display.Sprite;

/** An enemy: its hitbox, its attack reach, and a miniboss's or a bomb's countdown bar. */
class Foe {
	public var npc:NPCGameObject;
	public var body:Body = new Body();
	public var danger:Sprite = new Sprite();
	/** The part of the reach that is a Brute's fart, on a layer with its own opacity. */
	public var gas:Sprite = new Sprite();
	/** The yellow pieces, drawn under every red one. */
	public var waiting:Sprite = new Sprite();
	public var bar:Shape = new Shape();

	/**
	 * Where it can hit, around (x, y): the attack in progress, or else everything its weapons
	 * reach. Shots and magic only during a standard enemy's attack.
	 */
	public var shapes:Array<Shape2> = [];

	public var x:Float = 0;
	public var y:Float = 0;

	var prefs:Prefs;
	/** A miniboss or a boss. */
	public var big:Bool;
	/** A bomb or a mine. */
	public var bomb:Bool;
	/** Whether the bomb has gone off. */
	var spent:Bool = false;
	var script:ScriptTimeline;
	var lastFrame:Int = 0;
	var firstHit:Int = -1;
	var lastHit:Int = -1;
	/** The heading `shapes` was drawn for; -9999, which no heading is, to draw again. */
	var aim:Int = -9999;
	/** The frames on which the attack fires a shot, and how many are still to come. */
	var shotFrames:Array<Int> = [];
	var toFire:Int = 0;
	/** How many of those are about to leave. */
	var soon:Int = 0;
	/** A mine, garlic or firebomb: it lies waiting, with a trigger of its own. */
	var trap:Bool;
	static inline final BATTLEHEIM_BOSS = 50035;
	/** The frame of the hammer statue's swing, at 24 a second, on which the hammer lands. */
	static inline final HAMMER_LANDS = 82;
	/** Set by Main. */
	public static var log:String->Void;
	/** The attack's time, and the hammer statue's swing's. */
	var attackClock:FrameClock = new FrameClock();
	var swingClock:FrameClock = new FrameClock();
	/** Whether this statue's timing has been logged. */
	var timingLogged:Bool = false;
	public var kind:String;
	/** A trap of the floor itself: a gate, flames, arrows, spikes. */
	public var hazard:Bool;
	/** Whether a hazard is drawn in the danger color. */
	var hot:Bool = false;
	/** Set by Main: cached drawings move only on some frames, as each move has them drawn again. */
	public static var moveNow:Bool = true;
	var placed:Bool = false;
	var timed:Bool = false;
	/** An explosive barrel, by its name in the game's data. */
	public var barrel:Bool;
	/** Whether a barrel's spot has been taken from its hitbox. */
	var anchored:Bool = false;
	/** The last frame on which an area of the attack is live, and whether it is over. */
	var areaEnd:Int = -1;
	var areaOver:Bool = false;
	/** Whether `shapes` holds the reach of an enemy that is not attacking, and of which weapons. */
	public var resting:Bool = false;
	/** How `danger` is on screen: -1 not at all, 0 with the idle areas, 1 above them. */
	public var layered:Int = -1;
	var armed:Dynamic;

	public function new(npc:NPCGameObject, prefs:Prefs) {
		this.npc = npc;
		this.prefs = prefs;
		// The game gives a health bar to minibosses and bosses.
		big = npc.gmNpc != null && npc.gmNpc.HasHealthbar;
		kind = npc.gmNpc != null ? npc.gmNpc.Constant : null;
		bomb = isBomb(kind);
		trap = bomb && (kind.indexOf("MINE_PLACEABLE") >= 0 || kind == "GARLIC_NUKE_PLACEABLE" || kind.indexOf("FIRE") >= 0);
		// Only these explode. The Barrel Monster is an enemy, and smashable barrels are harmless.
		barrel = kind != null && kind.indexOf("EXPLODING_BARREL") >= 0;
		hazard = barrel || (!bomb && npc.gmNpc != null && npc.gmNpc.Species == "TRAP");
		bar.visible = false;
	}

	/**
	 * A floor trap: yellow while it cannot hurt, the danger color from the set time before its attack
	 * can hit until the last hit is over.
	 */
	public function watchHazard(reach:Reach, length:Float):Void {
		var playing:ScriptTimeline = current();
		var frames:Array<Dynamic> = null;
		if (playing != null) {
			var json:Dynamic = @:privateAccess playing.mScriptJson;
			if (json != null)
				frames = json.frames;
		}
		if (barrel) {
			watchBarrel(reach, playing, frames);
			return;
		}
		var now:Bool = false;
		if (frames != null) {
			var frame:Int = @:privateAccess playing.mLastExecutedFrame;
			if (playing != script || frame < lastFrame) {
				script = playing;
				timing(frames);
			}
			lastFrame = frame;
			now = hitSoon(reach, frame) && frame <= lastHit;
		} else
			script = null;
		var flames:Bool = kind.indexOf("FLAME") >= 0 || kind.indexOf("FIRE") >= 0 || kind.indexOf("LAVA") >= 0;
		// Flames burn while the game has the trap switched on, with or without an animation.
		if (flames && npc.triggerState)
			now = true;
		var heading:Int = Math.round(npc.heading / 4) * 4;
		var fresh:Bool = heading != aim;
		if (fresh) {
			shapes = reach.readTrap(npc, heading, length);
			// Only gates, arrows, flames and the hammer statue wait in yellow: spikes and the rest are always red.
			timed = flames || kind.indexOf("GATE") >= 0 || kind.indexOf("TRAP_STATUE_THOR") >= 0 || Reach.posts(npc) != null;
			for (shape in shapes) {
				if (shape.kind == Shape2.PATH)
					timed = true;
			}
		}
		if (!timed || kind.indexOf("SPIKE") >= 0)
			now = true;
		if (kind.indexOf("TRAP_STATUE_THOR") >= 0)
			now = hammerWarns(reach, frames != null ? lastFrame : -1);
		if (timed && kind.indexOf("SPIKE") < 0) {
			var hammer:Bool = kind.indexOf("TRAP_STATUE_THOR") >= 0;
			var attacking:Bool = frames != null && firstHit >= 0 && lastFrame <= lastHit;
			var active:Bool = hammer ? npc.triggerState : attacking || (flames && npc.triggerState);
			var delay:Float = hammer ? HAMMER_LANDS * FrameClock.FRAME_MS : (attacking ? firstHit * FrameClock.FRAME_MS : 0);
			if (rhythmWarns(reach, active, delay))
				now = true;
		}
		if (fresh || now != hot) {
			aim = heading;
			hot = now;
			resting = !now;
			for (shape in shapes) {
				var piece:Shape2 = shape;
				piece.tint = now ? -1 : prefs.waitColor;
				piece.waits = !now;
				piece.calm = !now;
			}
			draw(true);
		}
		place();
	}

	// When the trap last went off, and the time between its last two attacks.
	var wasActive:Null<Bool>;
	var startedAt:Int = -1;
	var period:Int = -1;
	var steady:Bool = false;

	/**
	 * Warns before an attack starts, for a trap that goes off in a steady rhythm: after two equal
	 * intervals, the next hit is expected one interval after the last.
	 */
	function rhythmWarns(reach:Reach, active:Bool, delay:Float):Bool {
		var time:Int = openfl.Lib.getTimer();
		// A trap first seen in the middle of an attack gives no start time.
		if (active && wasActive == false) {
			if (startedAt >= 0) {
				var gap:Int = time - startedAt;
				steady = period > 0 && Math.abs(gap - period) <= 150;
				period = gap;
			}
			startedAt = time;
		}
		wasActive = active;
		if (!steady)
			return false;
		var left:Float = startedAt + period + delay - time;
		return left <= lead(reach) && left > -150;
	}

	var probed:String;
	static var probes:Int = 0;

	/** Logs what the game says about a trap each time that changes, to fix the ones timed wrong. */
	public function probe():Void {
		if (log == null || probes >= 600)
			return;
		var playing:ScriptTimeline = current();
		var state:String = "on=" + npc.triggerState + " attack=" + (playing != null);
		if (state == probed)
			return;
		probed = state;
		probes++;
		var hits:String = "";
		if (playing != null) {
			var json:Dynamic = @:privateAccess playing.mScriptJson;
			if (json != null && json.frames != null) {
				timing(json.frames);
				// Read again by the caller.
				script = null;
				hits = " hits=" + firstHit + "-" + lastHit;
			}
		}
		log("trap " + kind + " at " + Std.int(npc.worldCenter.x) + "," + Std.int(npc.worldCenter.y) + " t=" + openfl.Lib.getTimer() + " " + state + hits);
	}

	/** Your ping in milliseconds, 0 when unknown. A lag spike must not leave areas red all the time. */
	static function ping(reach:Reach):Int {
		var account = @:privateAccess reach.facade.dbAccountInfo;
		var read:Int = account == null ? 0 : account.SocketPingMilsecs;
		// Unknown is -1.
		return Std.int(Math.max(0, Math.min(500, read)));
	}

	/**
	 * How long before a hit the danger color starts, in milliseconds. The server decides the hit from
	 * where you were half a ping ago, and you see its attack half a ping late.
	 */
	function lead(reach:Reach):Float {
		return prefs.redLead + ping(reach);
	}

	/** Whether the attack playing, on this frame, is close enough to its first hit to warn, or past it. */
	function hitSoon(reach:Reach, frame:Int):Bool {
		return firstHit >= 0 && firstHit * FrameClock.FRAME_MS - attackClock.ms(frame) <= lead(reach);
	}

	/**
	 * The hammer statue: red from the set time before the hammer can hit you, until it has landed.
	 * `frame` is the attack's, -1 when none is playing.
	 */
	function hammerWarns(reach:Reach, frame:Int):Bool {
		// The swing on screen has its own clock, started when the statue is switched on.
		var view = npc.actorView;
		var clip = npc.triggerState && view != null ? view.bodyAnimRenderer : null;
		var swing:Int = clip == null ? -1 : clip.currentFrame;
		if (frame >= 0 && !timingLogged && log != null) {
			timingLogged = true;
			log("hammer: attack frame " + frame + ", swing frame " + swing + ", ping " + ping(reach) + " ms");
		}
		if (swing >= 0 && swing <= HAMMER_LANDS + 1 && HAMMER_LANDS * FrameClock.FRAME_MS - swingClock.ms(swing) <= lead(reach))
			return true;
		return frame >= 0 && hitSoon(reach, frame) && frame <= lastHit;
	}

	/**
	 * A barrel: its blast in the waiting color until it is about to hit, then in the danger color for as
	 * long as it explodes.
	 */
	function watchBarrel(reach:Reach, playing:ScriptTimeline, frames:Array<Dynamic>):Void {
		var frame:Int = 0;
		var now:Bool = false;
		bar.visible = false;
		if (frames != null) {
			frame = @:privateAccess playing.mLastExecutedFrame;
			if (playing != script || frame < lastFrame) {
				script = playing;
				timing(frames);
			}
			lastFrame = frame;
			// The blast is still on screen for a moment after it hits.
			if (firstHit >= 0 && frame > lastHit + Reach.SHOT_WARNING)
				spent = true;
			now = hitSoon(reach, frame);
		} else if (npc.isDead())
			// Gone off while out of sight: nothing left to warn of.
			spent = true;
		if (spent) {
			hide();
			return;
		}
		var fresh:Bool = aim == -9999;
		if (fresh || now != hot) {
			if (fresh)
				shapes = reach.readTrap(npc, 0, 0, true);
			aim = 0;
			hot = now;
			resting = !now;
			for (shape in shapes) {
				var piece:Shape2 = shape;
				piece.tint = now ? -1 : prefs.waitColor;
				piece.waits = !now;
				piece.calm = !now;
			}
			draw(true);
		}
		place();
	}

	/** Death bombs, freeze bombs, mines and the like, by their name in the game's data. */
	static function isBomb(kind:String):Bool {
		// The heroes' own thrown bombs hurt enemies, not you.
		if (kind == null || kind.indexOf("CONSUMABLE_") == 0 || kind.indexOf("PARTY_BOMB") == 0)
			return false;
		return kind.indexOf("BOMB") >= 0 || kind.indexOf("MINE_PLACEABLE") >= 0 || kind == "GARLIC_NUKE_PLACEABLE";
	}

	/** Has the reach and the hitbox drawn again at the next frame. */
	public function redraw():Void {
		// No heading is ever this one.
		aim = -9999;
		body.redraw();
	}

	/** Removes the reach and the bar. */
	public function hide():Void {
		script = null;
		bar.visible = false;
		resting = false;
		aim = -9999;
		if (shapes.length == 0)
			return;
		shapes = [];
		danger.removeChildren();
		waiting.removeChildren();
		gas.removeChildren();
	}

	/** Reads the attack animation the enemy is playing, or its reach when it plays none. */
	public function watch(reach:Reach, shotLength:Float):Void {
		var playing:ScriptTimeline = current();
		var frames:Array<Dynamic> = null;
		if (playing != null) {
			var json:Dynamic = @:privateAccess playing.mScriptJson;
			if (json != null)
				frames = json.frames;
		}
		if (bomb && prefs.bombs) {
			watchBomb(reach, playing, frames);
			return;
		}
		if (frames == null) {
			script = null;
			rest(reach);
			return;
		}
		var frame:Int = @:privateAccess playing.mLastExecutedFrame;
		var heading:Int = Math.round(npc.heading / 4) * 4;
		var fresh:Bool = playing != script || frame < lastFrame;
		if (fresh) {
			script = playing;
			timing(frames);
		}
		lastFrame = frame;
		// Not an attack (hurt, teleport), or every hit has landed.
		if (firstHit < 0 || frame > lastHit) {
			rest(reach);
			return;
		}
		var pending:Int = 0;
		var close:Int = 0;
		for (at in shotFrames) {
			if (at > frame) {
				pending++;
				if (at - frame <= Reach.SHOT_WARNING)
					close++;
			}
		}
		// The pink bat's freeze hits once, then only its bolts are left: the circle goes.
		var pink:Bool = kind == "MINI_BOSS_IMP";
		var over:Bool = pink && frame > areaEnd + Reach.SHOT_WARNING;
		if (fresh || resting || heading != aim || pending != toFire || close != soon || over != areaOver) {
			toFire = pending;
			soon = close;
			areaOver = over;
			resting = false;
			aim = heading;
			var attack:GMAttack = @:privateAccess playing.mCurrentGMAttack;
			shapes = reach.readEnemy(npc, attack, frames, heading, frame, big ? 0 : shotLength, pink);
			draw(true);
		}
		place();
		showWindUp(frame);
	}

	/**
	 * A bomb is a danger as soon as it lies there: its blast shows at once, in the danger color, and
	 * the bar once its fuse burns.
	 */
	function watchBomb(reach:Reach, playing:ScriptTimeline, frames:Array<Dynamic>):Void {
		var frame:Int = 0;
		bar.visible = false;
		if (frames != null) {
			frame = @:privateAccess playing.mLastExecutedFrame;
			if (playing != script || frame < lastFrame) {
				script = playing;
				timing(frames);
			}
			lastFrame = frame;
			if (firstHit >= 0 && frame > lastHit)
				spent = true;
		}
		if (spent) {
			hide();
			return;
		}
		// Only traps lie waiting. Anything else with "bomb" in its name shows once it really attacks,
		// so that idle objects scattered on a floor draw no circles.
		// The floor of Battleheim's boss is strewn with trip mines that never go off: none is shown.
		if (kind == "MINE_PLACEABLE_ALL" && onMapNode(BATTLEHEIM_BOSS)) {
			hide();
			return;
		}
		if (!trap && (frames == null || firstHit < 0)) {
			hide();
			return;
		}
		resting = false;
		if (aim == -9999) {
			aim = 0;
			shapes = reach.readBomb(npc);
			if (trap)
				markTrap();
			draw(true);
		}
		place();
		if (frames != null)
			showWindUp(frame);
	}

	/** Whether the floor belongs to this dungeon, by its number in the game's data. */
	function onMapNode(node:Int):Bool {
		var floor = npc.distributedDungeonFloor;
		if (floor == null)
			return false;
		// The floor's `mapNodeId` can only be written: reading it always gives 0.
		var id:Int = @:privateAccess floor.mCurrentMapNodeId;
		return id == node;
	}

	/** A trap's blast in yellow, and its trigger on top in the danger color. */
	function markTrap():Void {
		for (i in 0...shapes.length) {
			var piece:Shape2 = shapes[i];
			piece.tint = prefs.waitColor;
			piece.waits = true;
		}
		// Its size is a setting: a trap may have no hitbox to take it from.
		var trigger = new Shape2(Shape2.CIRCLE, 0, 0, 0, 0, prefs.trigger);
		trigger.tint = prefs.dangerColor;
		shapes.push(trigger);
	}

	/** Shows what the enemy could hit from where it stands, facing where it faces. */
	function rest(reach:Reach):Void {
		bar.visible = false;
		// Not yet woken up, or out of play.
		if (!npc.isAttackable) {
			hide();
			return;
		}
		// Coarser than during an attack: every enemy on the floor goes through this.
		var heading:Int = Math.round(npc.heading / 8) * 8;
		var weapons:Dynamic = npc.weapons;
		if (!resting || heading != aim || weapons != armed) {
			resting = true;
			aim = heading;
			armed = weapons;
			shapes = reach.readIdle(npc, heading);
			draw(false);
		}
		place();
	}

	function place():Void {
		var center = npc.worldCenter;
		var bodies = barrel ? npc.navCollisions : null;
		var solid:Bool = bodies != null && bodies.length > 0;
		// A barrel loses its hitbox as it is hit: its blast stays where the hitbox was.
		if (!barrel || solid || !anchored) {
			x = center.x;
			y = center.y;
			anchored = solid;
		}
		if (!moveNow && placed)
			return;
		placed = true;
		danger.x = x;
		danger.y = y;
		waiting.x = x;
		waiting.y = y;
		gas.x = x;
		gas.y = y;
	}

	/** Purple, and yellow for a fart, until the attack starts: then all of it takes the danger color. */
	function draw(attacking:Bool):Void {
		placed = false;
		var color:Int = attacking ? prefs.dangerColor : prefs.idleColor;
		Draw.shapes(danger, [for (shape in shapes) if (!shape.fart && !shape.waits) shape], color);
		Draw.shapes(waiting, [for (shape in shapes) if (!shape.fart && shape.waits) shape], color);
		Draw.shapes(gas, [for (shape in shapes) if (shape.fart) shape], attacking ? prefs.dangerColor : prefs.fartColor);
	}

	function current():ScriptTimeline {
		var machine = npc.stateMachine;
		if (machine == null || !Std.isOfType(machine.currentState, ActorDefaultState))
			return null;
		var normal:ActorDefaultState = cast machine.currentState;
		if (!Std.isOfType(normal.currentSubState, ActorChoreographySubState))
			return null;
		var acting:ActorChoreographySubState = cast normal.currentSubState;
		var playing:ScriptTimeline = @:privateAccess acting.mCurrentScript;
		return playing != null && playing.isPlaying ? playing : null;
	}

	/** The first and last animation frames on which the attack does something to the heroes. */
	function timing(frames:Array<Dynamic>):Void {
		firstHit = -1;
		lastHit = -1;
		areaEnd = -1;
		shotFrames = [];
		for (frame in frames) {
			var actions:Array<Dynamic> = frame.actions;
			if (actions == null)
				continue;
			var at:Int = Std.int(frame.frame);
			for (action in actions) {
				var type:String = action.type;
				if (type != "circleCollider" && type != "rectangleCollider" && type != "projectile" && type != "spawnnpc"
					&& type != "spawnNpcForAttack" && type != "spawndoober")
					continue;
				if (type == "projectile")
					shotFrames.push(at);
				var until:Int = at;
				if (action.lifeTime != null)
					until += Std.int(action.lifeTime);
				if (firstHit < 0 || at < firstHit)
					firstHit = at;
				if (until > lastHit)
					lastHit = until;
				if ((type == "circleCollider" || type == "rectangleCollider") && until > areaEnd)
					areaEnd = until;
			}
		}
	}

	/** A bar under the enemy that empties as the first hit gets closer. */
	function showWindUp(frame:Int):Void {
		var left:Float = firstHit > 0 ? 1 - Math.max(0, frame) / firstHit : 0;
		bar.visible = left > 0 && !barrel && (big ? prefs.bar : bomb && prefs.bombs);
		if (!bar.visible)
			return;
		var bodies = npc.navCollisions;
		var size:Float = bodies != null && bodies.length > 0 ? Body.radius(bodies[0]) : 40;
		var width:Float = Math.max(80, size * 2);
		var g = bar.graphics;
		g.clear();
		g.beginFill(0x000000, 0.7);
		g.drawRect(-width / 2 - 2, -2, width + 4, 14);
		g.endFill();
		g.beginFill(prefs.barColor);
		g.drawRect(-width / 2, 0, width * left, 10);
		g.endFill();
		bar.x = x;
		bar.y = y + size + 12;
	}
}
