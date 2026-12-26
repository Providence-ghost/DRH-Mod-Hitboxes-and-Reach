package mods.hitboxes_and_reach;

import mods.api.Context;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.Slider;

/**
 * The mod's rows in the game's settings menu. The menu has no sub-headers, so each label starts with
 * its group: Reach, Enemy, Timer, Hitbox, Danger. A label fits about 19 characters, 15 on a slider.
 */
class Prefs {
	/** Colors with no row of their own. */
	public static inline final ORB_COLOR = 0x2448D8;
	public static inline final SCROLL_COLOR = 0x35E06A;
	public static inline final FART_COLOR = 0xFFD83D;
	public static inline final BAR_COLOR = 0xFF8C1A;

	/** The colors on offer, in menu order. */
	static final NAMES = ["Blue", "Cyan", "Green", "Yellow", "Orange", "Red", "Pink", "Purple", "White", "Gray", "Navy"];
	static final COLORS = [0x3FB8FF, 0x2EF2E2, 0x35E06A, 0xFFD83D, 0xFF8C1A, 0xFF2A2A, 0xFF5FB0, 0xE45CFF, 0xFFFFFF, 0x9A9A9A, 0x2448D8];

	var reachFlag:Flag;
	var reachColorChoice:Choice;
	var reachOpacitySlider:Slider;
	var dotFlag:Flag;
	var scrollFlag:Flag;

	var enemyFlag:Flag;
	var idleFlag:Flag;
	var enemyColorChoice:Choice;
	var enemyOpacitySlider:Slider;
	var lanesFlag:Flag;
	var laneLengthSlider:Slider;

	var barFlag:Flag;
	var bombFlag:Flag;

	var hitSelfFlag:Flag;
	var hitAlliesFlag:Flag;
	var hitFoesFlag:Flag;
	var youColorChoice:Choice;
	var allyColorChoice:Choice;
	var foeColorChoice:Choice;
	var hitboxOpacitySlider:Slider;

	var dangerColorChoice:Choice;
	var warningFlag:Flag;
	var allyWarningFlag:Flag;
	var targetFlag:Flag;

	/** Declares the rows, so call it from `init`. `changed` runs whenever one of them changes. */
	public function new(context:Context, changed:Void->Void) {
		// Your attack.
		reachFlag = flag(context, changed, "reach", "Reach: show", "Where your weapon's attack would hit.");
		reachColorChoice = color(context, changed, "reachColor", "Reach: color", "Blue");
		reachOpacitySlider = opacity(context, changed, "reachOpacity", "Reach opacity", 30);
		dotFlag = flag(context, changed, "dashDot", "Reach: dash dot", "Where a moving attack would take you.");
		scrollFlag = flag(context, changed, "scrollAllies", "Reach: mark allies", "Green on allies a heal or speed scroll reaches.");

		// Enemy attacks.
		enemyFlag = flag(context, changed, "enemyReach", "Enemy: reach", "Where enemies can hit. Danger color on attack.");
		idleFlag = flag(context, changed, "idleReach", "Enemy: when idle", "Also shows it while they are not attacking.");
		enemyColorChoice = color(context, changed, "enemyColor", "Enemy: idle color", "Purple");
		enemyOpacitySlider = opacity(context, changed, "enemyOpacity", "Enemy opacity", 40);
		lanesFlag = flag(context, changed, "shotLanes", "Enemy: shot lanes", "Where standard enemies' arrows and magic go.");
		laneLengthSlider = context.settings.slider("shotLaneLength", "Lane length cm", "Length on your screen.", 2, 20, 1, 8);
		laneLengthSlider.onChange(function(_) changed());

		// Countdown bars.
		barFlag = flag(context, changed, "bossBar", "Timer: minibosses", "Countdown bar under minibosses and bosses.");
		bombFlag = flag(context, changed, "bombs", "Timer: bombs", "Bomb blast area and countdown bar.");

		// Hitboxes.
		hitSelfFlag = flag(context, changed, "hitboxSelf", "Hitbox: mine", "Your hero's hitbox.");
		hitAlliesFlag = flag(context, changed, "hitboxAllies", "Hitbox: allies", "Other players' hitboxes.");
		hitFoesFlag = flag(context, changed, "hitboxFoes", "Hitbox: enemies", "Enemies' hitboxes.");
		youColorChoice = color(context, changed, "youColor", "Hitbox: my color", "Green");
		// A new id: the old "allyColor" had another default, which a saved file would keep.
		allyColorChoice = color(context, changed, "allyHitboxColor", "Hitbox: ally color", "Blue");
		foeColorChoice = color(context, changed, "foeColor", "Hitbox: foe color", "Gray");
		hitboxOpacitySlider = opacity(context, changed, "hitboxOpacity", "Hitbox opacity", 100);

		// Danger.
		dangerColorChoice = color(context, changed, "warningColor", "Danger color", "Red");
		warningFlag = flag(context, changed, "warnings", "Danger: on me", "Recolors your hitbox inside an enemy attack.");
		allyWarningFlag = flag(context, changed, "allyWarnings", "Danger: on allies", "Same for allies' hitboxes.", false);
		targetFlag = flag(context, changed, "targets", "Danger: targets", "Recolors enemies your attack can reach.");
	}

	public var reach(get, never):Bool;
	public var reachColor(get, never):Int;
	public var reachAlpha(get, never):Float;
	public var dot(get, never):Bool;
	public var scrollAllies(get, never):Bool;
	public var enemy(get, never):Bool;
	public var idle(get, never):Bool;
	/** For enemies that are not attacking. */
	public var idleColor(get, never):Int;
	public var enemyAlpha(get, never):Float;
	public var lanes(get, never):Bool;
	public var laneLength(get, never):Float;
	public var bar(get, never):Bool;
	public var bombs(get, never):Bool;
	public var hitSelf(get, never):Bool;
	public var hitAllies(get, never):Bool;
	public var hitFoes(get, never):Bool;
	public var youColor(get, never):Int;
	public var allyColor(get, never):Int;
	public var foeColor(get, never):Int;
	public var hitboxAlpha(get, never):Float;
	public var dangerColor(get, never):Int;
	public var warnings(get, never):Bool;
	public var allyWarnings(get, never):Bool;
	public var targets(get, never):Bool;

	function get_reach():Bool return reachFlag.value;
	function get_reachColor():Int return rgb(reachColorChoice);
	function get_reachAlpha():Float return reachOpacitySlider.value / 100;
	function get_dot():Bool return dotFlag.value;
	function get_scrollAllies():Bool return scrollFlag.value;
	function get_enemy():Bool return enemyFlag.value;
	function get_idle():Bool return idleFlag.value;
	function get_enemyAlpha():Float return enemyOpacitySlider.value / 100;
	function get_lanes():Bool return lanesFlag.value;
	function get_laneLength():Float return laneLengthSlider.value;
	function get_bar():Bool return barFlag.value;
	function get_bombs():Bool return bombFlag.value;
	function get_hitSelf():Bool return hitSelfFlag.value;
	function get_hitAllies():Bool return hitAlliesFlag.value;
	function get_hitFoes():Bool return hitFoesFlag.value;
	function get_youColor():Int return rgb(youColorChoice);
	function get_allyColor():Int return rgb(allyColorChoice);
	function get_foeColor():Int return rgb(foeColorChoice);
	function get_hitboxAlpha():Float return hitboxOpacitySlider.value / 100;
	function get_dangerColor():Int return rgb(dangerColorChoice);
	function get_warnings():Bool return warningFlag.value;
	function get_allyWarnings():Bool return allyWarningFlag.value;
	function get_targets():Bool return targetFlag.value;

	function get_idleColor():Int {
		// The original deep purple, kept as it was.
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

	static function flag(context:Context, changed:Void->Void, id:String, label:String, description:String, initial:Bool = true):Flag {
		var row:Flag = context.settings.flag(id, label, description, initial);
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
