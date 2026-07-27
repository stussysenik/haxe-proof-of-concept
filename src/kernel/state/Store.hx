package kernel.state;

import kernel.App;
import kernel.ir.Types;

/**
	Immutable state plus every state that came before it. Undo is not a feature
	here — it is what is left over once states are values and nothing is ever
	overwritten. A dispatch that changes nothing records nothing.
**/
class Store {
	public final doc:Doc;
	public final state:Dynamic;

	final history:Array<Dynamic>;

	public static function of(doc:Doc):Store {
		return new Store(doc, App.initial(doc), []);
	}

	function new(doc:Doc, state:Dynamic, history:Array<Dynamic>) {
		this.doc = doc;
		this.state = state;
		this.history = history;
	}

	public function dispatch(event:Event):Store {
		final next = App.step(doc, state, event);
		return next == state ? this : new Store(doc, next, history.concat([state]));
	}

	public function undo():Store {
		if (history.length == 0)
			return this;
		return new Store(doc, history[history.length - 1], history.slice(0, history.length - 1));
	}

	public var depth(get, never):Int;

	function get_depth():Int {
		return history.length;
	}
}
