package kernel.morph;

/**
	One settle curve. A critically-damped spring never overshoots, which is what
	a layout morph wants — normalised so `ease(0) == 0` and `ease(1) == 1`
	exactly, because a morph that does not land on its endpoints is a bug the
	renderer would have to paper over.
**/
class Ease {
	static inline final STIFFNESS = 6.0;

	public static function spring(t:Float):Float {
		if (t <= 0)
			return 0;
		if (t >= 1)
			return 1;
		return settle(t) / settle(1);
	}

	static inline function settle(t:Float):Float {
		final k = STIFFNESS * t;
		return 1 - Math.exp(-k) * (1 + k);
	}
}
