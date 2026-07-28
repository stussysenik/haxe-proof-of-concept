package kernel.emit;

import kernel.ir.Types.Action;

/**
	The emit seam. A framework-neutral element tree sitting between the IR and
	any source-code target.

	`Lower` produces one of these per document and every target consumes it, so
	the work that is the same everywhere — direction, spacing, sizing, colour —
	is done once. A target then differs only in how it spells interpolation,
	iteration, two-way binding and event dispatch.

	Crucially this tree keeps `Repeat` and `Interp` *unresolved*. A framework
	target wants the loop, not its unrolled result; `kernel.layout.Expand`
	already exists for the other case and is deliberately not reused here.
**/

/** One CSS declaration, value already serialised. **/
typedef Decl = {
	final prop:String;
	final value:String;
}

enum Attr {
	Static(name:String, value:String);

	/** Two-way binding of an input to a state path. **/
	Model(path:String, placeholder:String);

	/** An event that dispatches exactly one kernel intent. **/
	On(event:String, action:Action);
}

enum El {
	/**
		`id` is the IR node id; it becomes both the element's `data-id` and the
		name of its CSS class, which is what lets a canvas edit map a clicked
		element back to a document node.
	**/
	Elem(tag:String, id:String, attrs:Array<Attr>, decls:Array<Decl>, kids:Array<El>);

	Lit(text:String);

	/** Text read from a state path at run time. **/
	Interp(path:String);

	/**
		`body` instantiated once per item of the array at `bind`. `id` is the
		`each` node's own id, and it is load-bearing: the kernel namespaces
		instances as `items[0]/item.title`, so a target must reproduce that
		prefix or every emitted row collapses onto one identity and the canvas
		cannot tell row 2 from row 0.
	**/
	Repeat(id:String, bind:String, itemVar:String, body:El);
}
