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
		var kind:String = npc.gmNpc != null ? npc.gmNpc.Constant : null;
		bomb = isBomb(kind);
		bar.visible = false;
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
		for (at in shotFrames) {
			if (at > frame)
				pending++;
		}
		if (fresh || resting || heading != aim || pending != toFire) {
			toFire = pending;
			resting = false;
			aim = heading;
			var attack:GMAttack = @:privateAccess playing.mCurrentGMAttack;
			shapes = reach.readEnemy(npc, attack, frames, heading, frame, big ? 0 : shotLength);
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
		resting = false;
		if (aim == -9999) {
			aim = 0;
			shapes = reach.readBomb(npc);
			draw(true);
		}
		place();
		if (frames != null)
			showWindUp(frame);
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
		x = center.x;
		y = center.y;
		danger.x = x;
		danger.y = y;
		gas.x = x;
		gas.y = y;
	}

	/** Purple, and yellow for a fart, until the attack starts: then all of it takes the danger color. */
	function draw(attacking:Bool):Void {
		Draw.shapes(danger, [for (shape in shapes) if (!shape.fart) shape], attacking ? prefs.dangerColor : prefs.idleColor);
		Draw.shapes(gas, [for (shape in shapes) if (shape.fart) shape], attacking ? prefs.dangerColor : Prefs.FART_COLOR);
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
			}
		}
	}

	/** A bar under the enemy that empties as the first hit gets closer. */
	function showWindUp(frame:Int):Void {
		var left:Float = firstHit > 0 ? 1 - Math.max(0, frame) / firstHit : 0;
		bar.visible = left > 0 && (big ? prefs.bar : bomb && prefs.bombs);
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
		g.beginFill(Prefs.BAR_COLOR);
		g.drawRect(-width / 2, 0, width * left, 10);
		g.endFill();
		bar.x = x;
		bar.y = y + size + 12;
	}
}
