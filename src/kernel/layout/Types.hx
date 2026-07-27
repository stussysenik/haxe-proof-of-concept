package kernel.layout;

import kernel.ir.Types;

/**
	What a resolved frame draws. The renderer, the hit-tester and the morpher
	all consume `ResolvedFrame` as plain data — none of them ever sees the IR.
**/
enum Paint {
	PBox(style:Style);
	PText(text:String, size:Float, weight:Int, color:Int);
	PButton(label:String, action:Action);
	PInput(value:String, placeholder:String, bind:String);
}

typedef Viewport = {
	final w:Float;
	final h:Float;
}

/** Absolute geometry. `z` is emission index — painter's order. **/
typedef ResolvedFrame = {
	final id:String;
	final x:Float;
	final y:Float;
	final w:Float;
	final h:Float;
	final z:Int;
	final paint:Paint;

	/** 1 from the solver; only a morph's enter/exit ever changes it. **/
	final opacity:Float;
}
