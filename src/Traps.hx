package mods.hitboxes_and_reach;

import distributedObjects.DistributedDungeonFloor;
import distributedObjects.HeroGameObjectOwner;
import openfl.display.Shape;
import openfl.display.Sprite;

/**
 * The floor's spike tiles, one red shape each. How they are found, and their hit circles, come from the Trap Radar mod by Drandox.
 */
class Traps {
	/** Trap Radar's size for a spike tile its table does not know. */
	static inline final UNKNOWN_SPIKE = 54;

	/** Every spike tile's real hit circles, [x, y, radius] from the tile's spot (Trap Radar's table). */
	public static var SPIKE_SHAPES:Map<String, Array<Array<Int>>> = [
		"CASTLE_ARENA_TRAP_SPIKES" => [[2, -1, 31]],
		"CASTLE_ARENA_TRAP_SPIKES_A" => [[-108, 2, 15], [-87, -21, 15], [-64, 0, 15], [-34, -8, 15], [8, 9, 15], [37, 18, 15], [61, -4, 15], [93, 9, 15], [127, 0, 15]],
		"CASTLE_ARENA_TRAP_SPIKES_C" => [[-75, 0, 30], [-38, 0, 30], [0, 0, 30], [38, 0, 30], [75, 0, 30]],
		"CASTLE_ARENA_TRAP_SPIKES_D" => [[-125, -30, 25], [-89, -30, 25], [-54, -30, 25], [-18, -30, 25], [18, -30, 25], [54, -30, 25], [89, -30, 25], [125, -30, 25]],
		"CASTLE_ARENA_TRAP_SPIKES_E" => [[-150, 0, 30], [-107, 0, 30], [-64, 0, 30], [-21, 0, 30], [21, 0, 30], [64, 0, 30], [107, 0, 30], [150, 0, 30]],
		"CASTLE_ARENA_TRAP_SPIKES_G" => [[0, -131, 30], [0, -98, 30], [0, -64, 30], [0, -31, 30]],
		"CASTLE_ARENA_TRAP_SPIKES_H" => [[0, -190, 30], [0, -150, 30], [0, -110, 30], [0, -70, 30], [0, -30, 30]],
		"CASTLE_ARENA_TRAP_SPIKES_I" => [[0, -270, 30], [0, -230, 30], [0, -190, 30], [0, -150, 30], [0, -110, 30], [0, -70, 30], [0, -30, 30]],
		"CASTLE_CATACOMB_TRAP_SPIKES" => [[1, -27, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_A" => [[-36, -26, 31], [36, -26, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_B" => [[1, -27, 31], [-73, -27, 31], [78, -27, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_C" => [[-109, -30, 31], [-37, -30, 31], [32, -30, 31], [104, -30, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_D" => [[-149, -28, 31], [-73, -28, 31], [-3, -28, 31], [64, -28, 31], [138, -28, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_E" => [[0, -28, 31], [-1, 33, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_F" => [[-3, -62, 31], [-4, -2, 31], [-1, 55, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_G" => [[-6, -32, 31], [-5, -87, 31], [-1, 21, 31], [-5, 72, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_H" => [[-3, -115, 31], [-5, -57, 31], [-5, -8, 31], [-5, 47, 31], [-5, 98, 31]],
		"CASTLE_CATACOMB_TRAP_SPIKES_SKELETONSTATUE" => [[0, -15, 31]],
		"CASTLE_PRISON_TRAP_SPIKE" => [[-1, -41, 34]],
		"CASTLE_PRISON_TRAP_SPIKE_B" => [[-1, -41, 34]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_A" => [[-1, 0, 30]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_C" => [[0, 10, 30]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_D" => [[1, 8, 30]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_E" => [[1, 29, 30], [2, 90, 30], [2, 153, 30], [2, 216, 30]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_F" => [[2, 16, 30], [-2, 65, 30], [2, 115, 30], [-2, 164, 30]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_G" => [[-108, 23, 30], [-33, 21, 30], [40, 23, 30], [114, 21, 30]],
		"JURASSIC_AZTEC_TRAP_FLAMESPIKES_H" => [[-92, 13, 30], [-29, 13, 30], [36, 13, 30], [99, 13, 30]],
		"JURASSIC_AZTEC_TRAP_SPIKES" => [[1, -29, 36]],
		"JURASSIC_AZTEC_TRAP_SPIKES_COLUMN" => [[1, -208, 36], [1, -148, 36], [1, -88, 36], [1, -28, 36]],
		"JURASSIC_AZTEC_TRAP_SPIKES_ROW" => [[-108, -8, 36], [-34, -8, 36], [40, -8, 36], [114, -9, 36]],
		"JURASSIC_DINO_TRAP_SPIKES" => [[0, -3, 31]],
		"JURASSIC_DINO_TRAP_SPIKES_B" => [[2, -1, 42]],
		"JURASSIC_TRIBAL_TRAP_SPIKES" => [[0, -3, 31]],
		"JURASSIC_TRIBAL_TRAP_SPIKES_B" => [[1, -25, 31]],
		"NORDIC_CAVE_SPIKETRAP" => [[-1, -41, 34]],
		"NORDIC_TEMPLE_TRAP_SPIKE" => [[-1, -41, 34]],
		"NORDIC_VILLAGE_TRAP_SPIKES" => [[-1, 23, 29]]
	];

	var color:Int = 0xFF2A2A;

	/** The outlines. */
	public var art:Sprite = new Sprite();
	/** The insides, which Main puts with the enemies' areas. */
	public var insides:Sprite = new Sprite();

	// Drawn once, and again only when the floor or its tiles change.
	var floor:DistributedDungeonFloor;
	var count:Int = -1;
	var wait:Int = 0;
	var pieces:Array<Shape2> = [];
	var drawn:Array<Sprite> = [];
	var spots:Array<Array<Float>> = [];
	var seen:Map<String, Bool> = new Map();
	var log:String->Void;

	public function new(log:String->Void) {
		this.log = log;
	}

	/** Sets the spikes' color: they are drawn again in it. */
	public function paint(wanted:Int):Void {
		if (wanted == color)
			return;
		color = wanted;
		count = -1;
		wait = 0;
	}

	/** Whether a spike tile drawn here already stands for something at this spot. */
	public function covers(x:Float, y:Float):Bool {
		for (piece in pieces) {
			var circle:Shape2 = piece;
			var reach:Float = circle.r + 30;
			if ((x - circle.x) * (x - circle.x) + (y - circle.y) * (y - circle.y) < reach * reach)
				return true;
		}
		return false;
	}

	public function update(hero:HeroGameObjectOwner):Void {
		if (--wait > 0)
			return;
		wait = 12;
		var now:DistributedDungeonFloor = hero.distributedDungeonFloor;
		var list = now == null ? null : @:privateAccess now.mTileNetworkComponents;
		if (list == null || now.dungeonFloorFactory == null) {
			clear();
			floor = null;
			return;
		}
		if (now != floor || list.length != count)
			build(now);
		// Only what can be on screen is drawn by the game.
		var center = hero.worldCenter;
		for (i in 0...drawn.length) {
			var one:Sprite = drawn[i];
			var near:Bool = Math.abs(spots[i][0] - center.x) < 1400 && Math.abs(spots[i][1] - center.y) < 1000;
			if (one.visible != near) {
				one.visible = near;
				insides.getChildAt(i).visible = near;
			}
		}
	}

	function clear():Void {
		art.removeChildren();
		insides.removeChildren();
		pieces = [];
		drawn = [];
		spots = [];
		count = -1;
	}

	/** Spikes have no physics body: they are read from the level's data. */
	function build(now:DistributedDungeonFloor):Void {
		clear();
		var list = @:privateAccess now.mTileNetworkComponents;
		var library = @:privateAccess now.dungeonFloorFactory.tileFactory.mTileMap;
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
			var objects:Array<Dynamic> = data.LEObjects;
			for (object in objects) {
				if (Std.string(object.type) != "LETriggerable")
					continue;
				var kind:String = Std.string(object.constant);
				// SOUNDOBJ only plays the spike sound.
				if (kind.indexOf("SPIKE") < 0 || kind.indexOf("SOUNDOBJ") >= 0) {
					// Named in the log once, to find a trap that does not show.
					if (!seen.exists(kind)) {
						seen.set(kind, true);
						log("floor object not drawn: " + kind);
					}
					continue;
				}
				log("spike tile: " + kind + " at " + Std.int(tile.x + number(object.x)) + "," + Std.int(tile.y + number(object.y)));
				add(tile.x + number(object.x), tile.y + number(object.y), kind);
			}
		}
		floor = now;
		// A tile still loading: look again.
		count = complete ? list.length : -1;
	}

	function add(x:Float, y:Float, kind:String):Void {
		var parts:Array<Array<Int>> = SPIKE_SHAPES.exists(kind) ? SPIKE_SHAPES.get(kind) : [[0, 0, UNKNOWN_SPIKE]];
		var own:Array<Shape2> = [];
		var fill = new Shape();
		for (part in parts) {
			var circle = new Shape2(Shape2.CIRCLE, x + part[0], y + part[1], 0, 0, part[2]);
			own.push(circle);
			pieces.push(circle);
			fill.graphics.beginFill(color);
			fill.graphics.drawCircle(circle.x, circle.y, circle.r);
			fill.graphics.endFill();
		}
		// Only the outer edge: a row of spikes reads as one shape.
		var edge = new Shape();
		Outline.edges(edge.graphics, own, color);
		var one = new Sprite();
		insides.addChild(fill);
		one.addChild(edge);
		art.addChild(one);
		drawn.push(one);
		spots.push([x, y]);
	}

	/** The data leaves out a position of 0. */
	static function number(value:Dynamic):Float {
		if (value == null)
			return 0;
		var read:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(read) ? 0 : read;
	}
}
