package mods.reach_vision;

import mods.api.Context;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.Slider;

/** The mod's rows in the game's settings menu. Every default is the mod's original look. */
class Prefs {
	/** The colors on offer, in menu order. */
	static final NAMES = ["Blue", "Cyan", "Green", "Yellow", "Orange", "Red", "Pink", "Purple", "White", "Gray", "Navy"];
	static final COLORS = [0x3FB8FF, 0x2EF2E2, 0x35E06A, 0xFFD83D, 0xFF8C1A, 0xFF2A2A, 0xFF5FB0, 0xE45CFF, 0xFFFFFF, 0x9A9A9A, 0x2448D8];

	var reachFlag:Flag;
	var reachColorChoice:Choice;
	var reachOpacitySlider:Slider;
	var dotFlag:Flag;
	var orbColorChoice:Choice;
	var scrollFlag:Flag;
	var scrollColorChoice:Choice;
	var wallsFlag:Flag;

	var enemyFlag:Flag;
	var idleFlag:Flag;
	var enemyColorChoice:Choice;
	var enemyOpacitySlider:Slider;
	var lanesFlag:Flag;
	var laneLengthSlider:Slider;
	var fartColorChoice:Choice;
	var fartOpacitySlider:Slider;

	var hitboxFlag:Flag;
	var hitboxOpacitySlider:Slider;
	var youColorChoice:Choice;
	var allyColorChoice:Choice;
	var foeColorChoice:Choice;
	var warningFlag:Flag;
	var warningColorChoice:Choice;

	var barFlag:Flag;
	var barColorChoice:Choice;

	/** Declares the rows, so call it from `init`. `changed` runs whenever one of them changes. */
	public function new(context:Context, changed:Void->Void) {
		// Your attack.
		reachFlag = flag(context, changed, "reach", "Your attack reach", "Shows where your weapon's attack would hit.");
		reachColorChoice = color(context, changed, "reachColor", "Your reach color", "Blue");
		reachOpacitySlider = opacity(context, changed, "reachOpacity", "Your opacity", 30);
		dotFlag = flag(context, changed, "dashDot", "Dash dot", "Shows where a moving attack would take you.");
		wallsFlag = flag(context, changed, "walls", "Walls block reach", "Cuts your reach at walls, except Flame Pulse's and Meteor Orb's.");
		orbColorChoice = color(context, changed, "orbColor", "Orb normal color", "Navy");
		scrollFlag = flag(context, changed, "scrollAllies", "Scroll allies", "Marks allies in reach of a heal or speed scroll.");
		scrollColorChoice = color(context, changed, "scrollColor", "Ally in range color", "Green");

		// Enemy attacks.
		enemyFlag = flag(context, changed, "enemyReach", "Enemy reach", "Shows what enemies can hit up close.");
		idleFlag = flag(context, changed, "idleReach", "Idle enemy reach", "Also shows it while they are not attacking.");
		enemyColorChoice = color(context, changed, "enemyColor", "Enemy reach color", "Purple");
		enemyOpacitySlider = opacity(context, changed, "enemyOpacity", "Enemy opacity", 40);
		lanesFlag = flag(context, changed, "shotLanes", "Shot lanes", "Where standard enemies' arrows and magic will hit.");
		laneLengthSlider = context.settings.slider("shotLaneLength", "Shot lane length (cm)", "Length on your screen.", 2, 20, 1, 8);
		laneLengthSlider.onChange(function(_) changed());
		fartColorChoice = color(context, changed, "fartColor", "Brute fart color", "Yellow");
		fartOpacitySlider = opacity(context, changed, "fartOpacity", "Brute fart opacity", 40);

		// Hitboxes.
		hitboxFlag = flag(context, changed, "hitboxes", "Hitboxes", "Shows the hitboxes of players and enemies.");
		hitboxOpacitySlider = opacity(context, changed, "hitboxOpacity", "Hitbox opacity", 100);
		youColorChoice = color(context, changed, "youColor", "Your hitbox color", "Green");
		allyColorChoice = color(context, changed, "allyColor", "Ally hitbox color", "Yellow");
		foeColorChoice = color(context, changed, "foeColor", "Enemy hitbox color", "Gray");
		warningFlag = flag(context, changed, "warnings", "Danger warnings", "Changes a hitbox's color when it is in reach.");
		warningColorChoice = color(context, changed, "warningColor", "Warning color", "Red");

		// Minibosses and bosses.
		barFlag = flag(context, changed, "bossBar", "Miniboss bars", "Wind-up bar under minibosses and bosses.");
		barColorChoice = color(context, changed, "bossBarColor", "Bar color", "Orange");
	}

	public var reach(get, never):Bool;
	public var reachColor(get, never):Int;
	public var reachAlpha(get, never):Float;
	public var dot(get, never):Bool;
	public var orbColor(get, never):Int;
	public var scrollAllies(get, never):Bool;
	public var scrollColor(get, never):Int;
	public var walls(get, never):Bool;
	public var enemy(get, never):Bool;
	public var idle(get, never):Bool;
	public var enemyColor(get, never):Int;
	/** Deeper than `enemyColor`, for enemies that are not attacking. */
	public var idleColor(get, never):Int;
	public var enemyAlpha(get, never):Float;
	public var lanes(get, never):Bool;
	public var laneLength(get, never):Float;
	public var fartColor(get, never):Int;
	public var fartAlpha(get, never):Float;
	public var hitboxes(get, never):Bool;
	public var hitboxAlpha(get, never):Float;
	public var youColor(get, never):Int;
	public var allyColor(get, never):Int;
	public var foeColor(get, never):Int;
	public var warnings(get, never):Bool;
	public var warningColor(get, never):Int;
	public var bar(get, never):Bool;
	public var barColor(get, never):Int;

	function get_reach():Bool return reachFlag.value;
	function get_reachColor():Int return rgb(reachColorChoice);
	function get_reachAlpha():Float return reachOpacitySlider.value / 100;
	function get_dot():Bool return dotFlag.value;
	function get_orbColor():Int return rgb(orbColorChoice);
	function get_scrollAllies():Bool return scrollFlag.value;
	function get_scrollColor():Int return rgb(scrollColorChoice);
	function get_walls():Bool return wallsFlag.value;
	function get_enemy():Bool return enemyFlag.value;
	function get_idle():Bool return idleFlag.value;
	function get_enemyColor():Int return rgb(enemyColorChoice);
	function get_enemyAlpha():Float return enemyOpacitySlider.value / 100;
	function get_hitboxes():Bool return hitboxFlag.value;
	function get_hitboxAlpha():Float return hitboxOpacitySlider.value / 100;
	function get_youColor():Int return rgb(youColorChoice);
	function get_allyColor():Int return rgb(allyColorChoice);
	function get_foeColor():Int return rgb(foeColorChoice);
	function get_warnings():Bool return warningFlag.value;
	function get_warningColor():Int return rgb(warningColorChoice);
	function get_bar():Bool return barFlag.value;
	function get_barColor():Int return rgb(barColorChoice);

	function get_lanes():Bool return lanesFlag.value;
	function get_laneLength():Float return laneLengthSlider.value;
	function get_fartColor():Int return rgb(fartColorChoice);
	function get_fartAlpha():Float return fartOpacitySlider.value / 100;

	function get_idleColor():Int {
		// The original pair of purples, kept as it was.
		if (enemyColorChoice.value == "Purple")
			return 0x8A2BE2;
		var full:Int = rgb(enemyColorChoice);
		var red:Int = Std.int(((full >> 16) & 0xFF) * 0.65);
		var green:Int = Std.int(((full >> 8) & 0xFF) * 0.65);
		var blue:Int = Std.int((full & 0xFF) * 0.65);
		return (red << 16) | (green << 8) | blue;
	}

	static function rgb(choice:Choice):Int {
		return COLORS[NAMES.indexOf(choice.value)];
	}

	static function flag(context:Context, changed:Void->Void, id:String, label:String, description:String):Flag {
		var row:Flag = context.settings.flag(id, label, description, true);
		row.onChange(function(_) changed());
		return row;
	}

	static function color(context:Context, changed:Void->Void, id:String, label:String, initial:String):Choice {
		var choices:Array<Dynamic> = [for (name in NAMES) {value: name, label: name}];
		var row:Choice = context.settings.choice(id, label, "", choices, initial);
		row.onChange(function(_) changed());
		return row;
	}

	/** In percent: 100 is solid. */
	static function opacity(context:Context, changed:Void->Void, id:String, label:String, initial:Float):Slider {
		var row:Slider = context.settings.slider(id, label, "", 5, 100, 5, initial);
		row.onChange(function(_) changed());
		return row;
	}
}
