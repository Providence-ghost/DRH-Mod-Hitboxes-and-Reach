package mods.hitboxes_and_reach;

import mods.api.Context;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.Slider;

/**
 * The mod's rows in the game's settings menu. The menu has no sub-headers, so labels start with their
 * group, which also keeps them clear in a search. A label fits about 19 characters, 15 on a slider.
 */
class Prefs {
	/** The colors on offer, in menu order. */
	static final NAMES = ["Blue", "Cyan", "Green", "Yellow", "Orange", "Red", "Pink", "Purple", "White", "Gray", "Navy"];
	static final COLORS = [0x3FB8FF, 0x2EF2E2, 0x35E06A, 0xFFD83D, 0xFF8C1A, 0xFF2A2A, 0xFF5FB0, 0xE45CFF, 0xFFFFFF, 0x9A9A9A, 0x2448D8];

	var dangerColorChoice:Choice;
	var waitColorChoice:Choice;
	var reachFlag:Flag;
	var reachColorChoice:Choice;
	var reachAlphaSlider:Slider;
	var orbColorChoice:Choice;
	var dotFlag:Flag;
	var noBackdashFlag:Flag;
	var scrollAlliesFlag:Flag;
	var scrollColorChoice:Choice;
	var enemyFlag:Flag;
	var idleFlag:Flag;
	var enemyColorChoice:Choice;
	var enemyAlphaSlider:Slider;
	var fartColorChoice:Choice;
	var lanesFlag:Flag;
	var laneLengthSlider:Slider;
	var hitSelfFlag:Flag;
	var youColorChoice:Choice;
	var foeColorChoice:Choice;
	var hitboxAlphaSlider:Slider;
	var trapsFlag:Flag;
	var bombsFlag:Flag;
	var barFlag:Flag;
	var gateFlag:Flag;
	var gateColorChoice:Choice;
	var gateAlphaSlider:Slider;
	var triggersFlag:Flag;
	var redLeadSlider:Slider;
	var pathFlag:Flag;

	/** Declares the rows, so call it from `init`. `changed` runs whenever one of them changes. */
	public function new(context:Context, changed:Void->Void) {
		pathFlag = flag(context, changed, "pathToExit", "Safe Pathline", "A green line to the exit around traps. Yellow where there is no way around.", true);
		dangerColorChoice = color(context, changed, "warningColor", "Danger color", "Red");
		waitColorChoice = color(context, changed, "waitColor", "Waiting color", "Yellow");

		reachFlag = flag(context, changed, "reach", "Reach: show", "Where your weapon's attack would hit.", true);
		reachColorChoice = color(context, changed, "reachColor", "Reach: color", "Blue");
		reachAlphaSlider = opacity(context, changed, "reachOpacity", "Reach opacity", 20);
		orbColorChoice = color(context, changed, "orbColor", "Reach: orb color", "Navy");
		dotFlag = flag(context, changed, "dashDot", "Reach: dash dot", "Where a moving attack would take you.", true);
		noBackdashFlag = flag(context, changed, "noBackdash", "Reach: no backdash", "Removes the Long Sword's backward dash dot.", false);
		scrollAlliesFlag = flag(context, changed, "scrollAllies", "Reach: mark allies", "Marks allies a heal or speed scroll reaches.", true);
		scrollColorChoice = color(context, changed, "scrollColor", "Reach: ally color", "Green");

		enemyFlag = flag(context, changed, "enemyReach", "Enemy: reach", "Where enemies can hit. Danger color on attack.", true);
		idleFlag = flag(context, changed, "idleReach", "Enemy: when idle", "Also shows it while they are not attacking.", true);
		enemyColorChoice = color(context, changed, "enemyColor", "Enemy: idle color", "Purple");
		enemyAlphaSlider = opacity(context, changed, "enemyOpacity", "Enemy opacity", 30);
		fartColorChoice = color(context, changed, "fartColor", "Enemy: fart color", "Yellow");
		lanesFlag = flag(context, changed, "shotLanes", "Enemy: shot lanes", "Where standard enemies' arrows and magic go.", true);
		laneLengthSlider = slider(context, changed, "shotLaneLength", "Lane length cm", "Length on your screen.", 2, 20, 1, 6);

		hitSelfFlag = flag(context, changed, "hitboxSelf", "Hitbox: show", "Hitboxes of players and enemies.", true);
		youColorChoice = color(context, changed, "youColor", "Hitbox: my color", "Green");
		foeColorChoice = color(context, changed, "foeColor", "Hitbox: foe color", "Gray");
		hitboxAlphaSlider = opacity(context, changed, "hitboxOpacity", "Hitbox opacity", 100);

		trapsFlag = flag(context, changed, "naturalTraps", "Trap: show all", "The floor's own traps: spikes, gates, flames, arrows, barrels.", true);
		redLeadSlider = slider(context, changed, "trapRedLead", "Red warning ms",
			"How long before a trap or barrel can hit you it turns red. Your ping is added.", 0, 1000, 20, 200);
		bombsFlag = flag(context, changed, "bombs", "Bomb: warnings", "Bomb blast area and countdown bar.", true);

		barFlag = flag(context, changed, "bossBar", "Timer: minibosses", "Countdown bar under minibosses and bosses.", true);

		gateFlag = flag(context, changed, "gate", "Gate: show", "The spot that takes you to the next floor.", true);
		gateColorChoice = color(context, changed, "gateExitColor", "Gate: color", "Cyan");
		gateAlphaSlider = opacity(context, changed, "gateExitOpacity", "Gate opacity", 100);

		triggersFlag = flag(context, changed, "floorTriggers", "Trigger: show", "Hidden floor triggers: red calls mobs, purple a boss.", true);
	}

	public var dangerColor(get, never):Int;
	public var waitColor(get, never):Int;
	public var warnings(get, never):Bool;
	public var allyWarnings(get, never):Bool;
	public var targets(get, never):Bool;
	public var flat(get, never):Bool;
	public var reach(get, never):Bool;
	public var reachColor(get, never):Int;
	public var reachAlpha(get, never):Float;
	public var orbColor(get, never):Int;
	public var dot(get, never):Bool;
	public var noBackdash(get, never):Bool;
	public var scrollAllies(get, never):Bool;
	public var scrollColor(get, never):Int;
	public var enemy(get, never):Bool;
	public var idle(get, never):Bool;
	public var enemyAlpha(get, never):Float;
	public var fartColor(get, never):Int;
	public var lanes(get, never):Bool;
	public var laneLength(get, never):Float;
	public var hitSelf(get, never):Bool;
	public var youColor(get, never):Int;
	public var hitAllies(get, never):Bool;
	public var allyColor(get, never):Int;
	public var hitFoes(get, never):Bool;
	public var foeColor(get, never):Int;
	public var hitboxAlpha(get, never):Float;
	public var traps(get, never):Bool;
	public var spikes(get, never):Bool;
	public var spikeColor(get, never):Int;
	public var barrels(get, never):Bool;
	public var bombs(get, never):Bool;
	public var trigger(get, never):Float;
	public var bar(get, never):Bool;
	public var barColor(get, never):Int;
	public var gate(get, never):Bool;
	public var gateColor(get, never):Int;
	public var gateAlpha(get, never):Float;
	public var triggers(get, never):Bool;
	public var redLead(get, never):Float;
	public var path(get, never):Bool;
	/** For enemies that are not attacking. */
	public var idleColor(get, never):Int;

	function get_dangerColor():Int return rgb(dangerColorChoice);
	function get_waitColor():Int return rgb(waitColorChoice);
	function get_warnings():Bool return true;
	function get_allyWarnings():Bool return false;
	function get_targets():Bool return true;
	function get_flat():Bool return true;
	function get_reach():Bool return reachFlag.value;
	function get_reachColor():Int return rgb(reachColorChoice);
	function get_reachAlpha():Float return reachAlphaSlider.value / 100;
	function get_orbColor():Int return rgb(orbColorChoice);
	function get_dot():Bool return dotFlag.value;
	function get_noBackdash():Bool return noBackdashFlag.value;
	function get_scrollAllies():Bool return scrollAlliesFlag.value;
	function get_scrollColor():Int return rgb(scrollColorChoice);
	function get_enemy():Bool return enemyFlag.value;
	function get_idle():Bool return idleFlag.value;
	function get_enemyAlpha():Float return enemyAlphaSlider.value / 100;
	function get_fartColor():Int return rgb(fartColorChoice);
	function get_lanes():Bool return lanesFlag.value;
	function get_laneLength():Float return laneLengthSlider.value;
	function get_hitSelf():Bool return hitSelfFlag.value;
	function get_youColor():Int return rgb(youColorChoice);
	function get_hitAllies():Bool return hitSelfFlag.value;
	function get_allyColor():Int return 0x3FB8FF;
	function get_hitFoes():Bool return hitSelfFlag.value;
	function get_foeColor():Int return rgb(foeColorChoice);
	function get_hitboxAlpha():Float return hitboxAlphaSlider.value / 100;
	function get_traps():Bool return trapsFlag.value;
	function get_spikes():Bool return true;
	function get_spikeColor():Int return 0xFF2A2A;
	function get_barrels():Bool return true;
	function get_bombs():Bool return bombsFlag.value;
	function get_trigger():Float return 60;
	function get_bar():Bool return barFlag.value;
	function get_barColor():Int return 0xFF8C1A;
	function get_gate():Bool return gateFlag.value;
	function get_gateColor():Int return rgb(gateColorChoice);
	function get_gateAlpha():Float return gateAlphaSlider.value / 100;
	function get_triggers():Bool return triggersFlag.value;
	function get_redLead():Float return redLeadSlider.value;
	function get_path():Bool return pathFlag.value;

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

	function flag(context:Context, changed:Void->Void, id:String, label:String, description:String, initial:Bool):Flag {
		var row:Flag = context.settings.flag(id, label, description, initial);
		row.onChange(function(_) changed());
		return row;
	}

	function color(context:Context, changed:Void->Void, id:String, label:String, initial:String):Choice {
		var choices:Array<Dynamic> = [for (name in NAMES) {value: name, label: name}];
		var row:Choice = context.settings.choice(id, label, "", choices, initial);
		row.onChange(function(_) changed());
		return row;
	}

	/** In percent: 100 is solid. */
	function opacity(context:Context, changed:Void->Void, id:String, label:String, initial:Float):Slider {
		return slider(context, changed, id, label, "", 5, 100, 5, initial);
	}

	function slider(context:Context, changed:Void->Void, id:String, label:String, description:String, least:Float, most:Float, step:Float,
			initial:Float):Slider {
		var row:Slider = context.settings.slider(id, label, description, least, most, step, initial);
		row.onChange(function(_) changed());
		return row;
	}
}
