package kernel.state;

import kernel.App;
import kernel.ir.Types;

/**
	Immutable state plus every state that came before it. Undo is not a feature
	here — it is what is left over once states are values and nothing is ever
	overwritten. A dispatch that changes nothing records nothing.

	History remembers the **document** alongside the state, because at author
	time both of them change: typing into a form edits the data, dragging a
	frame edits the layout, and one undo stack over both is what makes ⌘Z mean
	"undo the last thing I did" rather than "undo the last thing of one
	particular kind".
**/
class Store {
	public final doc:Doc;
	public final state:Dynamic;

	final history:Array<{doc:Doc, state:Dynamic}>;

	public static function of(doc:Doc):Store {
		return new Store(doc, App.initial(doc), []);
	}

	function new(doc:Doc, state:Dynamic, history:Array<{doc:Doc, state:Dynamic}>) {
		this.doc = doc;
		this.state = state;
		this.history = history;
	}

	public function dispatch(event:Event):Store {
		final next = App.step(doc, state, event);
		return next == state ? this : new Store(doc, next, remembered());
	}

	/**
		A new document over the state the app is already in — the author-time
		swap. The state survives the edit, which is the whole claim: a layout you
		rearranged is still the app you were using, not a reload of it.
	**/
	public function withDoc(next:Doc):Store {
		return next == doc ? this : new Store(next, state, remembered());
	}

	/**
		A different document over the same state and the same history. Unlike
		`withDoc` this remembers nothing, because the swap is not itself an edit —
		it is *implied* by a state change that was already recorded. Navigation
		uses it: the pose lives in the state, so the pose document is derived from
		the state rather than chosen beside it, and remembering the swap as well
		would make one undo walk backwards through a transition nobody made.
	**/
	public function retarget(next:Doc):Store {
		return next == doc ? this : new Store(next, state, history);
	}

	public function undo():Store {
		if (history.length == 0)
			return this;
		final was = history[history.length - 1];
		return new Store(was.doc, was.state, history.slice(0, history.length - 1));
	}

	inline function remembered():Array<{doc:Doc, state:Dynamic}> {
		return history.concat([{doc: doc, state: state}]);
	}

	public var depth(get, never):Int;

	function get_depth():Int {
		return history.length;
	}
}
