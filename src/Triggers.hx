package mods.hitboxes_and_reach;

import distributedObjects.DistributedDungeonFloor;
import distributedObjects.HeroGameObjectOwner;
import facade.DBFacade;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import starling.display.DisplayObject;
import starling.display.Image;
import starling.display.Quad;
import starling.display.Sprite;
import starling.styles.MeshStyle;
import starling.textures.Texture;

/** A drawn trigger that fades once walked through. */
typedef TriggerZone = {
	var x:Float;
	var y:Float;
	var radius:Float;
	var once:Bool;
	var used:Bool;
	var ring:Image;
	var parts:Array<DisplayObject>;
}

/**
 * The floor's hidden triggers that call enemies, drawn on the ground under the characters at their real size.
 * Red calls mobs (a line goes to each cave), purple calls a boss. The drawings and the way triggers are read
 * come from the Trap Radar mod by Drandox, without its text.
 */
class Triggers {
	static inline final SPAWN_COLOR = 0xFF4A4A;
	static inline final BOSS_COLOR = 0xC04BFF;
	static inline final TRAP_COLOR = 0xFFA126;
	static inline final BOSS_MARK_RADIUS = 120.0;
	/** The game counts your hero's body touching the trigger, not just its centre. */
	static inline final HERO_RADIUS = 22.0;
	static inline final RING_SIZE = 256;
	static inline final USED_ALPHA = 0.25;

	var facade:DBFacade;
	var log:String->Void;

	/** Under the actors, following the background's camera. */
	var mount:Sprite;
	var backdrop:Dynamic;

	var floor:DistributedDungeonFloor;
	var count:Int = -1;
	var wait:Int = 0;
	var tick:Int = 0;
	var zones:Array<TriggerZone> = [];
	/** Once-only triggers already walked through on this floor, kept when it is drawn again. */
	var walked:Map<String, Bool> = new Map();
	/** The ring pictures, made once and kept. */
	var rings:Map<Int, Texture> = new Map();
	var bitmaps:Array<BitmapData> = [];
	var failed:Bool = false;

	public function new(log:String->Void) {
		this.log = log;
	}

	public function hide():Void {
		if (mount != null)
			mount.visible = false;
	}

	public function update(game:DBFacade, hero:HeroGameObjectOwner):Void {
		if (failed)
			return;
		facade = game;
		// An error here only stops the triggers, not the rest of the mod.
		try {
			refresh(hero);
		} catch (error:Dynamic) {
			failed = true;
			clear();
			log("floor triggers stopped after an error: " + Std.string(error));
		}
	}

	public function dispose():Void {
		clear();
		walked = new Map();
		floor = null;
		for (texture in rings)
			texture.dispose();
		for (bitmap in bitmaps)
			bitmap.dispose();
		rings = new Map();
		bitmaps = [];
	}

	function refresh(hero:HeroGameObjectOwner):Void {
		var now:DistributedDungeonFloor = hero.distributedDungeonFloor;
		var list = now == null ? null : @:privateAccess now.mTileNetworkComponents;
		if (list == null || now.dungeonFloorFactory == null) {
			clear();
			walked = new Map();
			floor = null;
			return;
		}
		if (now != floor) {
			clear();
			walked = new Map();
			floor = now;
		}
		// Drawn once, and again only when the floor gains tiles.
		if (list.length != count && --wait <= 0) {
			wait = 12;
			build(now);
		}
		if (mount == null || !attach()) {
			hide();
			return;
		}
		mount.visible = true;
		mount.transformationMatrix = backdrop.transformationMatrix;
		if (++tick % 6 == 0)
			fadeWalked(hero);
	}

	/** Puts the mount right under the actors. */
	function attach():Bool {
		if (mount.parent != null && backdrop != null)
			return true;
		var manager = facade.starlingLayerManager;
		var background:Dynamic = manager == null ? null : manager.getLayer(10);
		var actors:Dynamic = manager == null ? null : manager.getLayer(20);
		if (background == null || actors == null || actors.parent == null)
			return false;
		backdrop = background;
		actors.parent.addChildAt(mount, actors.parent.getChildIndex(actors));
		return true;
	}

	/** Removes the drawings. The next update draws them again. */
	function clear():Void {
		if (mount != null) {
			mount.removeFromParent(true);
			mount = null;
		}
		backdrop = null;
		zones = [];
		count = -1;
		wait = 0;
	}

	function build(now:DistributedDungeonFloor):Void {
		clear();
		wait = 12;
		var list = @:privateAccess now.mTileNetworkComponents;
		var factory = now.dungeonFloorFactory.tileFactory;
		if (factory == null)
			return;
		var library = @:privateAccess factory.mTileMap;
		var links = readLinks(factory);
		mount = new Sprite();
		mount.touchable = false;
		var complete:Bool = true;
		for (i in 0...list.length) {
			var tile = list[i];
			var data:Dynamic = library.itemFor(tile.tileId);
			if (data == null) {
				complete = false;
				continue;
			}
			if (data.LEObjects == null)
				continue;
			buildTile(tile.x, tile.y, data.LEObjects, links);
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

	function buildTile(tileX:Float, tileY:Float, objects:Array<Dynamic>, links:Map<String, Array<String>>):Void {
		var byId = new Map<String, Dynamic>();
		for (o in objects) {
			var id = Reflect.field(o, "id");
			if (id != null)
				byId.set(Std.string(id), o);
		}
		for (o in objects) {
			var kind = Std.string(Reflect.field(o, "constant"));
			// Buttons, levers and statues you hit can call mobs too.
			var hitTrigger = Std.string(Reflect.field(o, "type")) == "LETrigger" && (kind == "NPC_LIFE_TRIGGER" || kind == "NPC_DAMAGE_TRIGGER");
			if (!hitTrigger && kind != "PROXIMITY_TRIGGER" && kind != "PROXIMITY_ALL_HERO" && kind != "PROXIMITY_LOCAL_HERO")
				continue;
			var radius = hitTrigger ? 45.0 : num(Reflect.field(o, "radius"));
			if (radius <= 0)
				continue;
			// Follow the links, through logic gates, to what the trigger finally sets off.
			var spawners:Array<Dynamic> = [];
			var seen = new Map<String, Bool>();
			var stack = [Std.string(Reflect.field(o, "id"))];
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
					// Gates, and triggers a trigger starts (such as a timer), pass the signal on.
					if (type == "LETriggerGate" || type == "LETrigger")
						stack.push(id);
					else if (type.indexOf("LENPCGenerator") == 0)
						spawners.push(target);
				}
			}
			// Triggers that only set off traps get no circle.
			if (spawners.length == 0)
				continue;
			var boss = false;
			for (spawner in spawners)
				if (isBoss(Std.string(Reflect.field(spawner, "spawnConstant"))))
					boss = true;
			var cx = tileX + num(Reflect.field(o, "x"));
			var cy = tileY + num(Reflect.field(o, "y"));
			if (hitTrigger) {
				var thing:Dynamic = byId.get(Std.string(Reflect.field(o, "npcId")));
				if (thing != null) {
					cx = tileX + num(Reflect.field(thing, "x"));
					cy = tileY + num(Reflect.field(thing, "y"));
				}
			}
			var color = boss ? BOSS_COLOR : SPAWN_COLOR;
			// A button gets a bigger, solid ring.
			var ring = circle(color, cx, cy, (hitTrigger ? 70 : radius) + HERO_RADIUS);
			var once = !hitTrigger && Reflect.field(o, "triggerOnce") == true;
			var zone:TriggerZone = {x: cx, y: cy, radius: radius, once: once, used: false, ring: ring, parts: []};
			for (spawner in spawners) {
				var sx = tileX + num(Reflect.field(spawner, "x"));
				var sy = tileY + num(Reflect.field(spawner, "y"));
				var bossHere = isBoss(Std.string(Reflect.field(spawner, "spawnConstant")));
				var spawnColor = bossHere ? BOSS_COLOR : SPAWN_COLOR;
				zone.parts.push(line(cx, cy, sx, sy, spawnColor));
				// Mobs called in by a button come out here: an orange circle marks the spot.
				if (hitTrigger) {
					var area = circle(TRAP_COLOR, sx, sy, 120);
					area.alpha = 0.8;
					zone.parts.push(area);
				}
				if (bossHere) {
					zone.parts.push(circle(BOSS_COLOR, sx, sy, BOSS_MARK_RADIUS));
				} else {
					var diamond = new Quad(18, 18, spawnColor);
					diamond.pivotX = diamond.pivotY = 9;
					diamond.rotation = Math.PI / 4;
					diamond.x = sx;
					diamond.y = sy;
					mount.addChild(diamond);
					zone.parts.push(diamond);
				}
			}
			if (once && walked.exists(spot(zone)))
				fade(zone);
			zones.push(zone);
		}
	}

	/** A spawner that sends a miniboss or boss: the game's MINIBOSS slot, a rival hero, or a named big foe. */
	function isBoss(kind:String):Bool {
		var k = kind.toUpperCase();
		if (!(k.indexOf("BOSS") >= 0 || k.indexOf("RIVAL_") == 0 || k == "JUGGERNAUT" || k == "BLUE_DRAGON"))
			return false;
		// Decorations named after bosses are props, not bosses.
		if (k.indexOf("FROZEN") >= 0 || k.indexOf("SLEEPING") >= 0 || k.indexOf("STATUE") >= 0 || k.indexOf("_WALL") >= 0)
			return false;
		try {
			var byName:Dynamic = Reflect.field(facade.gameMaster, "npcByConstant");
			var gm:Dynamic = byName == null ? null : byName.get(kind);
			if (gm != null && (gm.CharType == "PROP" || gm.Species == "CONTAINER" || gm.Species == "DOOR" || gm.Species == "TRAP"))
				return false;
		} catch (_:Dynamic) {}
		return true;
	}

	function circle(color:Int, x:Float, y:Float, radius:Float):Image {
		var image = new Image(ringTexture(color));
		image.setStyle(new MeshStyle());
		image.pivotX = image.pivotY = RING_SIZE / 2;
		image.scaleX = image.scaleY = radius / (RING_SIZE / 2 - 4);
		image.x = x;
		image.y = y;
		mount.addChild(image);
		return image;
	}

	function line(x1:Float, y1:Float, x2:Float, y2:Float, color:Int):Quad {
		var dx = x2 - x1;
		var dy = y2 - y1;
		var q = new Quad(Math.max(1, Math.sqrt(dx * dx + dy * dy)), 5, color);
		q.pivotY = 2.5;
		q.alpha = 0.9;
		q.x = x1;
		q.y = y1;
		q.rotation = Math.atan2(dy, dx);
		mount.addChild(q);
		return q;
	}

	function ringTexture(color:Int):Texture {
		var made = rings.get(color);
		if (made != null)
			return made;
		// The red rings are a little stronger than the others.
		var strong = color == SPAWN_COLOR;
		var shape = new openfl.display.Sprite();
		var r = RING_SIZE / 2 - 4;
		shape.graphics.beginFill(color, strong ? 0.2 : 0.13);
		shape.graphics.lineStyle(strong ? 7 : 5, color, 1);
		shape.graphics.drawCircle(0, 0, r);
		shape.graphics.endFill();
		shape.graphics.lineStyle(2, 0xFFFFFF, 0.35);
		shape.graphics.drawCircle(0, 0, r - 5);
		var bitmap = new BitmapData(RING_SIZE, RING_SIZE, true, 0);
		bitmap.draw(shape, new Matrix(1, 0, 0, 1, RING_SIZE / 2, RING_SIZE / 2));
		var texture = Texture.fromBitmapData(bitmap, false);
		bitmaps.push(bitmap);
		rings.set(color, texture);
		return texture;
	}

	/** Fades a once-only circle after your hero has stood in it. */
	function fadeWalked(hero:HeroGameObjectOwner):Void {
		var at = hero.position;
		for (zone in zones) {
			if (zone.used || !zone.once)
				continue;
			var dx = at.x - zone.x;
			var dy = at.y - zone.y;
			if (dx * dx + dy * dy <= zone.radius * zone.radius) {
				walked.set(spot(zone), true);
				fade(zone);
			}
		}
	}

	function fade(zone:TriggerZone):Void {
		zone.used = true;
		zone.ring.alpha = USED_ALPHA;
		for (part in zone.parts)
			part.alpha = USED_ALPHA * 0.6;
	}

	static function spot(zone:TriggerZone):String {
		return Std.int(zone.x) + "," + Std.int(zone.y);
	}

	static function num(value:Dynamic):Float {
		if (value == null)
			return 0;
		var n = Std.parseFloat(Std.string(value));
		return Math.isNaN(n) ? 0 : n;
	}
}
