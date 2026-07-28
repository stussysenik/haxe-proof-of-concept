package kernel.state;

import kernel.ir.Types;

/**
	Values a document declares instead of storing. Two ops is deliberate: a
	dashboard needs a live total without the IR growing an expression language.
	A third op is a protocol decision, not a convenience.
**/
class Derive {
	public static function apply(entries:Array<DerivedEntry>, state:Dynamic):Dynamic {
		var out = state;
		for (e in entries)
			out = Paths.set(out, e.key, value(e.derivation, e.where, out));
		return out;
	}

	static function value(d:Derivation, where:Null<Predicate>, state:Dynamic):Dynamic {
		return switch d {
			case Count(of):
				Std.string(items(state, of, where).length);

			case Sum(of, field):
				var cents = 0;
				for (item in items(state, of, where)) {
					final raw = Reflect.isObject(item) ? Reflect.field(item, field) : null;
					final n = raw == null ? Math.NaN : Std.parseFloat(Std.string(raw));
					if (!Math.isNaN(n))
						cents += Math.round(n * 100);
				}
				fixed2(cents);
		}
	}

	static function items(state:Dynamic, path:String, where:Null<Predicate>):Array<Dynamic> {
		final v = Paths.get(state, path);
		final all:Array<Dynamic> = Std.isOfType(v, Array) ? v : [];
		if (where == null)
			return all;
		// A missing field is not a match: an item that does not carry the
		// partitioning field belongs to no partition rather than to all of them.
		return all.filter(item -> {
			final raw = Reflect.isObject(item) ? Reflect.field(item, where.field) : null;
			raw != null && Std.string(raw) == where.value;
		});
	}

	/** Integer-cents formatting so every target prints the same string. **/
	static function fixed2(cents:Int):String {
		final sign = cents < 0 ? "-" : "";
		final abs = cents < 0 ? -cents : cents;
		return sign + Std.int(abs / 100) + "." + StringTools.lpad(Std.string(abs % 100), "0", 2);
	}
}
