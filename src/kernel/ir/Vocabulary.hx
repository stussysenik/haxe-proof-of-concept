package kernel.ir;

/**
	The closed state-operation vocabulary — part of the protocol, not of any
	implementation. The parser rejects any intent that is not a key here, or
	that omits or invents a parameter, so a malformed app fails at load rather
	than at tap time. Adding an op is a documented protocol decision.
**/
class Vocabulary {
	public static final OPS:Map<String, Array<String>> = [
		"append" => ["target", "from"],
		"removeAt" => ["target"],
		"replaceAt" => ["target", "from"],
		"loadAt" => ["target", "into"],
		"set" => ["target", "value"],
		"setAt" => ["target", "field", "value"],
		"clear" => ["target"]
	];
}
