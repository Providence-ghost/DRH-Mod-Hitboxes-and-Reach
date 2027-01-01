package mods.hitboxes_and_reach;

import distributedObjects.DistributedDungeonFloor;
import distributedObjects.HeroGameObjectOwner;
import distributedObjects.NPCGameObject;
import facade.DBFacade;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import starling.display.Image;
import starling.display.Quad;
import starling.display.Sprite;
import starling.styles.MeshStyle;
import starling.textures.Texture;

/** A spot the path goes around: a spike tile's hit circle, or a hidden trigger. */
typedef PathZone = {
	var x:Float;
	var y:Float;
	var radius:Float;
	var spike:Bool;
	/** A trigger that calls mobs. */
	var spawns:Bool;
	/** Costs nothing: a trigger you have to hit, or spikes that have been lowered. */
	var noCost:Bool;
	/** Spikes that are up for good, which block the way. */
	var standing:Bool;
	/** The spike tile's own spot. */
	var ox:Float;
	var oy:Float;
	var nordic:Bool;
	var solid:Bool;
}

/**
 * A green line on the ground from you to the floor's exit, going around traps and mob triggers when it can.
 * Yellow where there is no way around. The path finder and the way the line is drawn come from the Trap Radar
 * mod by Drandox.
 */
class PathLine {
	static inline final HERO_RADIUS = 22.0;
	static inline final SPIKE_MARGIN = 6;
	static inline final UNKNOWN_SPIKE = 54;
	static inline final DISC_SIZE = 32;
	static inline final PIECES = 160;
	static inline final ROUTE_CELLS = 142;
	static inline final GLOW_WIDTH = 28.0;
	static inline final CORE_WIDTH = 13.0;
	static inline final PATH_GLOW = 0x2FAF55;
	static inline final PATH_CORE = 0xD8FFE0;
	static inline final RISK_GLOW = 0xC9A21F;
	static inline final RISK_CORE = 0xFFF4B8;

	var log:String->Void;
	var facade:DBFacade;

	/** Under the actors, following the background's camera. */
	var mount:Sprite;
	var backdrop:Dynamic;
	var disc:Texture;
	var discBitmap:BitmapData;
	var glowPieces:Array<Quad> = [];
	var corePieces:Array<Quad> = [];
	var glowJoints:Array<Image> = [];
	var coreJoints:Array<Image> = [];

	var floor:DistributedDungeonFloor;
	var count:Int = -1;
	var wait:Int = 0;
	var frame:Int = 0;
	var zones:Array<PathZone> = [];
	var tiles:Array<{x:Float, y:Float}> = [];
	var spawnPoints:Array<Array<Float>> = [];
	var softSpots:Array<Array<Float>> = [];
	var timedSpots:Array<Array<Float>> = [];
	var hasExit:Bool = false;
	var exitX:Float = 0;
	var exitY:Float = 0;
	var spikeCount:Int = 0;

	var path:SafePath;
	var nextPath:SafePath;
	var lastPath:SafePath;
	var lastRoute:Array<Array<Float>>;
	var lastHeroX:Float = -1e9;
	var lastHeroY:Float = -1e9;
	var bodyCount:Int = -1;
	var pathStart:Float = 0;
	var spikeRebuild:Bool = false;
	var lastCutOffRebuild:Float = 0;
	var lastWallCheck:Float = 0;
	var wallCheckGap:Float = 1.5;
	var lastWallRebuild:Float = 0;
	var wallRebuilds:Int = 0;

	var trapSeen:Map<Int, {on:Bool, firstUp:Bool, flips:Int, since:Float, timed:Bool}> = new Map();
	var zoneTrap:Map<Int, Int> = new Map();
	var failed:Bool = false;

	public function new(log:String->Void) {
		this.log = log;
	}

	public function hide():Void {
		if (mount != null)
			mount.visible = false;
	}

	/** `npcs` are the actors on the floor: the spike traps among them say whether they are up. */
	public function update(game:DBFacade, hero:HeroGameObjectOwner, npcs:Array<NPCGameObject>):Void {
		if (failed)
			return;
		facade = game;
		// An error here only stops the path, not the rest of the mod.
		try {
			refresh(hero, npcs);
		} catch (error:Dynamic) {
			failed = true;
			clear();
			log("path to exit stopped after an error: " + Std.string(error));
		}
	}

	public function dispose():Void {
		clear();
		floor = null;
		if (disc != null)
			disc.dispose();
		if (discBitmap != null)
			discBitmap.dispose();
		disc = null;
		discBitmap = null;
	}

	function refresh(hero:HeroGameObjectOwner, npcs:Array<NPCGameObject>):Void {
		var now:DistributedDungeonFloor = hero.distributedDungeonFloor;
		var list = now == null ? null : @:privateAccess now.mTileNetworkComponents;
		if (list == null || now.dungeonFloorFactory == null) {
			clear();
			floor = null;
			return;
		}
		if (now != floor) {
			clear();
			floor = now;
		}
		// Read once, and again only when the floor gains tiles.
		if (list.length != count && --wait <= 0) {
			wait = 12;
			read(now);
		}
		if (!hasExit || floor.box2DWorld == null) {
			hide();
			return;
		}
		if (path == null) {
			pathStart = haxe.Timer.stamp();
			path = startPath();
		}
		if (mount == null)
			build();
		if (!attach()) {
			hide();
			return;
		}
		mount.visible = true;
		mount.transformationMatrix = backdrop.transformationMatrix;
		frame++;
		if (spikeCount > 0 && frame % 30 == 15)
			watchSpikes(npcs);
		if (!path.ready) {
			path.work(0.003);
			return;
		}
		// Rooms' walls appear as you get near them: when there are more, the path is worked out again in
		// the background. Often in a floor's first seconds, then now and then.
		var early = haxe.Timer.stamp() - pathStart < 6;
		if (nextPath == null && (early ? frame % 30 == 0 : frame % 300 == 150) && fixedBodies() > bodyCount)
			nextPath = startPath();
		if (spikeRebuild && nextPath == null) {
			spikeRebuild = false;
			nextPath = startPath();
		}
		if (nextPath != null) {
			nextPath.work(0.002);
			if (nextPath.ready) {
				path = nextPath;
				nextPath = null;
			}
		}
		if (frame % 6 == 3)
			draw(hero);
	}

	/** Forgets the floor. The next update reads it again. */
	function clear():Void {
		if (mount != null) {
			mount.removeFromParent(true);
			mount = null;
		}
		backdrop = null;
		glowPieces = [];
		corePieces = [];
		glowJoints = [];
		coreJoints = [];
		count = -1;
		wait = 0;
		zones = [];
		tiles = [];
		spawnPoints = [];
		softSpots = [];
		timedSpots = [];
		hasExit = false;
		spikeCount = 0;
		path = null;
		nextPath = null;
		lastPath = null;
		lastRoute = null;
		lastHeroX = lastHeroY = -1e9;
		bodyCount = -1;
		spikeRebuild = false;
		wallRebuilds = 0;
		wallCheckGap = 1.5;
		trapSeen = new Map();
		zoneTrap = new Map();
	}

	/** The exit, the spikes and the triggers, from the level's data. */
	function read(now:DistributedDungeonFloor):Void {
		var factory = now.dungeonFloorFactory.tileFactory;
		if (factory == null)
			return;
		clear();
		wait = 12;
		var list = @:privateAccess now.mTileNetworkComponents;
		var library = @:privateAccess factory.mTileMap;
		var links = readLinks(factory);
		var complete:Bool = true;
		for (i in 0...list.length) {
			var tile = list[i];
			tiles.push({x: tile.x, y: tile.y});
			var data:Dynamic = library.itemFor(tile.tileId);
			if (data == null) {
				complete = false;
				continue;
			}
			if (data.LEObjects != null)
				readTile(tile.x, tile.y, data.LEObjects, links);
		}
		// A tile still loading: look again.
		count = complete ? list.length : -1;
	}

	/** Trigger id -> the ids it sets off, from the tile library's link table. */
	function readLinks(factory:Dynamic):Map<String, Array<String>> {
		var links = new Map<String, Array<String>>();
		var whole:Dynamic = Reflect.field(factory, "mTileLibraryJson");
		var table:Array<Dynamic> = whole == null ? null : cast Reflect.field(whole, "LETriggers");
		if (table != null) {
			for (link in table) {
				var from = Std.string(Reflect.field(link, "triggerId"));
				var to = Std.string(Reflect.field(link, "triggerableId"));
				var targets = links.get(from);
				if (targets == null) {
					targets = [];
					links.set(from, targets);
				}
				targets.push(to);
			}
		}
		return links;
	}

	/** Whether a thing a trigger sets off can hurt you. Gates, walls, messages, sounds and plates cannot. */
	static function harmful(kind:String):Bool {
		for (word in ["WALL", "GATE", "SOUNDOBJ", "MESSAGE", "PLAY_SOUND", "FLOOR_COMPLETE", "TIMELINE", "CLIENT_EVENT"])
			if (kind.indexOf(word) >= 0)
				return false;
		return !StringTools.endsWith(kind, "_TRIGGER") && kind.indexOf("_TRAP_TRIGGER_") < 0;
	}

	function readTile(tileX:Float, tileY:Float, objects:Array<Dynamic>, links:Map<String, Array<String>>):Void {
		var byId = new Map<String, Dynamic>();
		for (o in objects) {
			var id = Reflect.field(o, "id");
			if (id != null)
				byId.set(Std.string(id), o);
		}
		for (o in objects) {
			var kind = Std.string(Reflect.field(o, "constant"));
			var type = Std.string(Reflect.field(o, "type"));
			var x = tileX + num(Reflect.field(o, "x"));
			var y = tileY + num(Reflect.field(o, "y"));
			if (kind == "JASONS_DUNGEON_EXIT" && !hasExit) {
				hasExit = true;
				exitX = x;
				exitY = y;
			}
			if (type == "LETriggerable" && kind.indexOf("SPIKE") >= 0) {
				// SOUNDOBJ only plays the spike sound.
				if (kind.indexOf("SOUNDOBJ") >= 0)
					continue;
				var parts:Array<Array<Int>> = Traps.SPIKE_SHAPES.exists(kind) ? Traps.SPIKE_SHAPES.get(kind) : [[0, 0, UNKNOWN_SPIKE - SPIKE_MARGIN]];
				for (part in parts)
					zones.push({x: x + part[0], y: y + part[1], radius: part[2] + SPIKE_MARGIN, spike: true, spawns: false,
						noCost: false, standing: false, ox: x, oy: y, nordic: kind.indexOf("NORDIC") >= 0, solid: false});
				spikeCount++;
				continue;
			}
			// Smashable spikes only block you: gone around when that is cheap.
			if (type == "LENPC" && kind.indexOf("GROUND_SPIKES") >= 0) {
				softSpots.push([x, y]);
				continue;
			}
			// Traps on a timer go up and down: their spikes never count as lowered.
			if (type == "LETrigger" && kind.indexOf("AUTO_TIMER_TRIGGER") >= 0) {
				if (num(Reflect.field(o, "intervalTime")) > 0) {
					for (target in setOff(o, byId, links)) {
						if (Std.string(Reflect.field(target, "type")) == "LETriggerable" && harmful(Std.string(Reflect.field(target, "constant"))))
							timedSpots.push([tileX + num(Reflect.field(target, "x")), tileY + num(Reflect.field(target, "y"))]);
					}
				}
				continue;
			}
			var hitTrigger = type == "LETrigger" && (kind == "NPC_LIFE_TRIGGER" || kind == "NPC_DAMAGE_TRIGGER");
			if (!hitTrigger && kind != "PROXIMITY_TRIGGER" && kind != "PROXIMITY_ALL_HERO" && kind != "PROXIMITY_LOCAL_HERO")
				continue;
			var radius = hitTrigger ? 45.0 : num(Reflect.field(o, "radius"));
			if (radius <= 0)
				continue;
			var spawners:Array<Dynamic> = [];
			var traps = 0;
			for (target in setOff(o, byId, links)) {
				var what = Std.string(Reflect.field(target, "type"));
				if (what.indexOf("LENPCGenerator") == 0)
					spawners.push(target);
				else if (what == "LETriggerable" && harmful(Std.string(Reflect.field(target, "constant"))))
					traps++;
			}
			if (spawners.length == 0 && (traps == 0 || hitTrigger))
				continue;
			if (hitTrigger) {
				var thing:Dynamic = byId.get(Std.string(Reflect.field(o, "npcId")));
				if (thing != null) {
					x = tileX + num(Reflect.field(thing, "x"));
					y = tileY + num(Reflect.field(thing, "y"));
				}
			}
			zones.push({x: x, y: y, radius: radius, spike: false, spawns: spawners.length > 0, noCost: hitTrigger,
				standing: false, ox: x, oy: y, nordic: false, solid: false});
			for (spawner in spawners)
				spawnPoints.push([tileX + num(Reflect.field(spawner, "x")), tileY + num(Reflect.field(spawner, "y"))]);
		}
	}

	/** What a trigger finally sets off, following the links through logic gates and timers. */
	function setOff(trigger:Dynamic, byId:Map<String, Dynamic>, links:Map<String, Array<String>>):Array<Dynamic> {
		var found:Array<Dynamic> = [];
		var seen = new Map<String, Bool>();
		var stack = [Std.string(Reflect.field(trigger, "id"))];
		while (stack.length > 0) {
			var next = links.get(stack.pop());
			if (next == null)
				continue;
			for (id in next) {
				if (seen.exists(id))
					continue;
				seen.set(id, true);
				var target:Dynamic = byId.get(id);
				if (target == null)
					continue;
				var type = Std.string(Reflect.field(target, "type"));
				if (type == "LETriggerGate" || type == "LETrigger")
					stack.push(id);
				else
					found.push(target);
			}
		}
		return found;
	}

	function startPath():SafePath {
		bodyCount = fixedBodies();
		var made = new SafePath(floor, cast tiles, cast zones, exitX, exitY);
		made.spawnPoints = spawnPoints;
		made.softSpots = softSpots;
		return made;
	}

	/** How many wall-like bodies the floor has: walls and props, not mobs or heroes. */
	function fixedBodies():Int {
		var total = 0;
		var body = floor.box2DWorld.GetBodyList();
		while (body != null) {
			if (body.GetType() == 0)
				total++;
			else if (body.IsActive()) {
				var data = body.GetUserData();
				var npc:NPCGameObject = data == null || floor.remoteActors == null ? null : Std.downcast(floor.remoteActors.itemFor(data), NPCGameObject);
				if ((npc != null && npc.isProp) || (npc == null && SafePath.looseWall(floor, body)))
					total++;
			}
			body = body.GetNext();
		}
		return total;
	}

	/**
	 * Spikes lowered by clearing the room, a plate or a switch stop counting: ones that were up when first
	 * seen, then went down and stayed down for a second.
	 */
	function watchSpikes(npcs:Array<NPCGameObject>):Void {
		var now = haxe.Timer.stamp();
		var traps:Array<Array<Float>> = [];
		for (npc in npcs) {
			if (npc.isDestroyed || npc.gmNpc == null || npc.gmNpc.Species != "TRAP")
				continue;
			var x = num(Reflect.getProperty(npc, "positionX"));
			var y = num(Reflect.getProperty(npc, "positionY"));
			var on = Reflect.getProperty(npc, "triggerState") == true;
			var id = Std.int(npc.id);
			var state = trapSeen.get(id);
			if (state == null) {
				var timed = false;
				for (spot in timedSpots)
					if ((spot[0] - x) * (spot[0] - x) + (spot[1] - y) * (spot[1] - y) < 60 * 60)
						timed = true;
				trapSeen.set(id, {on: on, firstUp: on, flips: 0, since: now, timed: timed});
			} else if (state.on != on) {
				state.on = on;
				state.flips++;
				state.since = now;
			}
			traps.push([x, y, id]);
		}
		var raised = false;
		var changed = false;
		for (i in 0...zones.length) {
			var zone = zones[i];
			if (!zone.spike)
				continue;
			var id = zoneTrap.exists(i) ? zoneTrap.get(i) : -1;
			if (id < 0) {
				var best = 80.0 * 80.0;
				for (trap in traps) {
					var apart = (trap[0] - zone.ox) * (trap[0] - zone.ox) + (trap[1] - zone.oy) * (trap[1] - zone.oy);
					if (apart < best) {
						best = apart;
						id = Std.int(trap[2]);
					}
				}
				if (id < 0)
					continue;
				zoneTrap.set(i, id);
			}
			var state = trapSeen.get(id);
			if (state == null)
				continue;
			var low = state.firstUp && !state.on && state.flips == 1 && !state.timed && now - state.since >= 1.0;
			var standing = state.firstUp && state.on && state.flips == 0 && !state.timed;
			if (standing != zone.standing) {
				zone.standing = standing;
				if (standing)
					raised = true;
				changed = true;
			}
			if (low != zone.noCost) {
				zone.noCost = low;
				if (!low)
					raised = true;
				changed = true;
			}
		}
		// Spikes coming up restart the path at once; spikes going down only open a way, which can wait.
		if (changed && path != null) {
			if (raised || nextPath == null) {
				nextPath = startPath();
				spikeRebuild = false;
			} else
				spikeRebuild = true;
		}
	}

	/** The pieces of the line, made once a floor: a wide soft glow, then a bright core, round at the bends. */
	function build():Void {
		if (disc == null) {
			var shape = new openfl.display.Sprite();
			shape.graphics.beginFill(0xFFFFFF, 1);
			shape.graphics.drawCircle(0, 0, DISC_SIZE / 2 - 2);
			shape.graphics.endFill();
			discBitmap = new BitmapData(DISC_SIZE, DISC_SIZE, true, 0);
			discBitmap.draw(shape, new Matrix(1, 0, 0, 1, DISC_SIZE / 2, DISC_SIZE / 2));
			disc = Texture.fromBitmapData(discBitmap, false);
		}
		mount = new Sprite();
		mount.touchable = false;
		for (layer in 0...2) {
			for (i in 0...PIECES) {
				var piece = new Quad(10, 10, PATH_GLOW);
				piece.pivotY = 5;
				piece.visible = false;
				mount.addChild(piece);
				(layer == 0 ? glowPieces : corePieces).push(piece);
			}
			for (i in 0...PIECES + 1) {
				var joint = new Image(disc);
				joint.setStyle(new MeshStyle());
				joint.pivotX = joint.pivotY = DISC_SIZE / 2;
				joint.visible = false;
				mount.addChild(joint);
				(layer == 0 ? glowJoints : coreJoints).push(joint);
			}
		}
		lastPath = null;
	}

	/** Keeps the line right under the actors, above the trigger circles. */
	function attach():Bool {
		var manager = facade.starlingLayerManager;
		var background:Dynamic = manager == null ? null : manager.getLayer(10);
		var actors:Dynamic = manager == null ? null : manager.getLayer(20);
		if (background == null || actors == null || actors.parent == null)
			return false;
		backdrop = background;
		if (mount.parent != actors.parent || actors.parent.getChildIndex(mount) != actors.parent.getChildIndex(actors) - 1) {
			mount.removeFromParent();
			actors.parent.addChildAt(mount, actors.parent.getChildIndex(actors));
		}
		return true;
	}

	function draw(hero:HeroGameObjectOwner):Void {
		var at = hero.position;
		var heroX:Float = at.x;
		var heroY:Float = at.y;
		// Worked out again only when you have moved or the path was rebuilt; sooner near walls and danger.
		var moved = Math.abs(heroX - lastHeroX) + Math.abs(heroY - lastHeroY);
		var nearDanger = path.tight(heroX, heroY) || path.risky(heroX, heroY);
		if (!nearDanger && lastRoute != null)
			for (k in 1...Std.int(Math.min(4, lastRoute.length)))
				if (path.tight(lastRoute[k][0], lastRoute[k][1]) || path.risky(lastRoute[k][0], lastRoute[k][1])) {
					nearDanger = true;
					break;
				}
		if (path == lastPath && moved < (nearDanger ? 20 : 40))
			return;
		lastHeroX = heroX;
		lastHeroY = heroY;
		lastPath = path;
		var points = path.smoothRoute(heroX, heroY, Std.int(Math.max(ROUTE_CELLS, ROUTE_CELLS * 60 / path.step)));
		lastRoute = points.copy();
		// Spikes that are up are solid: when the only way crosses them, the line stops at them.
		if (points.length >= 2) {
			var cut = -1;
			var cutX = 0.0;
			var cutY = 0.0;
			// Standing among spikes, the stretch you are already in does not count.
			var clear = path.costAt(heroX, heroY) < SafePath.SPIKE_UP_COST;
			for (k in 1...points.length) {
				if (cut >= 0)
					break;
				var ax = points[k - 1][0];
				var ay = points[k - 1][1];
				var bx = points[k][0];
				var by = points[k][1];
				var steps = Std.int(Math.max(1, Math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay)) / 10));
				for (m in 0...steps + 1) {
					var x = ax + (bx - ax) * m / steps;
					var y = ay + (by - ay) * m / steps;
					if (path.costAt(x, y) < SafePath.SPIKE_UP_COST)
						clear = true;
					else if (clear) {
						cut = k;
						cutX = x;
						cutY = y;
						break;
					}
				}
			}
			if (cut >= 0) {
				points = points.slice(0, cut);
				points.push([cutX, cutY]);
			}
		}
		var now = haxe.Timer.stamp();
		// Boxed in by a gate that opens later: look again every few seconds.
		if (points.length < 2 && path.missReason.indexOf("cut off") >= 0 && nextPath == null && now - lastCutOffRebuild > 4) {
			lastCutOffRebuild = now;
			nextPath = startPath();
			lastPath = null;
		}
		// The line near you is checked against the walls the game has now, and worked out again if it
		// goes through one: at most 3 times a floor.
		if (points.length >= 2 && now - lastWallCheck > wallCheckGap) {
			lastWallCheck = now;
			var nearEnd = 1;
			while (nearEnd < points.length
				&& (points[nearEnd][0] - heroX) * (points[nearEnd][0] - heroX) + (points[nearEnd][1] - heroY) * (points[nearEnd][1] - heroY) < 1100 * 1100)
				nearEnd++;
			var hit = path.wallHit(points.slice(0, Std.int(Math.min(points.length, nearEnd + 1))));
			// A slow check is made less often from then on.
			if ((haxe.Timer.stamp() - now) * 1000 > 3)
				wallCheckGap = 5;
			if (hit != null && nextPath == null && wallRebuilds < 3 && now - lastWallRebuild > 10) {
				wallRebuilds++;
				lastWallRebuild = now;
				nextPath = startPath();
				lastPath = null;
			}
		}
		paint(points, now);
	}

	function paint(points:Array<Array<Float>>, now:Float):Void {
		var total = Std.int(Math.min(points.length - 1, PIECES));
		if (total < 0)
			total = 0;
		var risky:Array<Bool> = [];
		for (i in 0...total) {
			var a = points[i];
			var b = points[i + 1];
			risky.push(path.risky(a[0], a[1]) || path.risky(b[0], b[1]) || path.risky((a[0] + b[0]) / 2, (a[1] + b[1]) / 2));
		}
		for (layer in 0...2) {
			var pieces = layer == 0 ? glowPieces : corePieces;
			var joints = layer == 0 ? glowJoints : coreJoints;
			var thick = layer == 0 ? GLOW_WIDTH : CORE_WIDTH;
			var solid = layer == 0 ? 0.4 : 0.95;
			for (i in 0...total) {
				var a = points[i];
				var b = points[i + 1];
				var dx = b[0] - a[0];
				var dy = b[1] - a[1];
				var danger = risky[i];
				var color = layer == 0 ? (danger ? RISK_GLOW : PATH_GLOW) : (danger ? RISK_CORE : PATH_CORE);
				// Wider and gently pulsing where it has to cross danger.
				var width = danger ? thick * 1.6 : thick;
				// The far end fades a little.
				var fade = Math.max(1, Math.min(6, total / 4));
				var alpha = solid * Math.max(0.6, Math.min(1, (total - i) / fade));
				if (danger)
					alpha *= 0.75 + 0.25 * Math.sin(now * 6);
				var piece = pieces[i];
				// Sized while unturned: sizing a turned piece measures it wrong.
				piece.rotation = 0;
				piece.scaleX = Math.sqrt(dx * dx + dy * dy) / 10;
				piece.scaleY = width / 10;
				piece.x = a[0];
				piece.y = a[1];
				piece.rotation = Math.atan2(dy, dx);
				piece.color = color;
				piece.alpha = alpha;
				piece.visible = true;
				var joint = joints[i];
				joint.scaleX = joint.scaleY = width / (DISC_SIZE - 4);
				joint.x = a[0];
				joint.y = a[1];
				joint.color = color;
				joint.alpha = alpha;
				joint.visible = true;
			}
			for (j in total...pieces.length)
				pieces[j].visible = false;
			for (j in total...joints.length)
				joints[j].visible = false;
		}
	}

	static function num(value:Dynamic):Float {
		if (value == null)
			return 0;
		var n = Std.parseFloat(Std.string(value));
		return Math.isNaN(n) ? 0 : n;
	}
}
