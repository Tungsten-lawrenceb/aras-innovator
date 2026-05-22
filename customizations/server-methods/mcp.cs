// MCP_NumberPart -- Aras server-side Method (C#).
//
// Bound to the Part ItemType's `onBeforeAdd` event. Generates an Tungsten
// part number (ABB-CCCC-DD) from the Part's classification path.
//
// Behavior:
// - If item_number is already set on the incoming Part, do nothing. This
//   lets BoM imports preserve their existing numbers and lets operators
//   override the variant suffix when they need to.
// - Otherwise: read the classification path (e.g. "Component/311 - Resistors SM"),
//   extract the leaf, take the first 3 chars as the ABB, validate that
//   they are digits, and call inn.getNextSequence("Part_<ABB>") to get the
//   running sequence. Default variant = "01".
//
// The variant defaults to "01" per Part_Numbers.md spec. If you need to
// create a non-01 variant, supply item_number explicitly.
//
// Errors via inn.newError(...). These propagate as Aras faults on insert,
// rejecting the Part creation if the classification is missing or malformed.

Innovator inn = this.getInnovator();

string existing = this.getProperty("item_number", "");
if (!string.IsNullOrWhiteSpace(existing))
{
    // Caller supplied an explicit part number -- preserve it.
    return this;
}

string classification = this.getProperty("classification", "");
if (string.IsNullOrWhiteSpace(classification))
{
    return inn.newError(
        "Cannot auto-number Part: classification is required " +
        "(e.g. 'Component/311 - Resistors SM'). Pass an explicit " +
        "item_number to bypass auto-numbering."
    );
}

// Take the leaf -- last segment after '/'. E.g. "Component/311 - Resistors SM"
// -> "311 - Resistors SM".
string[] segs = classification.Split('/');
string leaf = segs[segs.Length - 1];
if (leaf.Length < 3)
{
    return inn.newError("Classification leaf too short to extract ABB: " + classification);
}
string abb = leaf.Substring(0, 3);
if (!System.Text.RegularExpressions.Regex.IsMatch(abb, @"^\d{3}$"))
{
    return inn.newError(
        "Classification leaf does not start with a 3-digit ABB code: " +
        leaf + ". Expected leaf shape like '311 - Resistors SM'."
    );
}

string seqName = "Part_" + abb;
string nextVal = inn.getNextSequence(seqName);
if (string.IsNullOrEmpty(nextVal))
{
    return inn.newError("Sequence " + seqName + " not found or returned empty.");
}

int seqInt;
if (!int.TryParse(nextVal, out seqInt))
{
    return inn.newError("Sequence " + seqName + " returned non-integer: " + nextVal);
}

string variant = this.getProperty("major_rev", "");
// major_rev is the wrong knob -- use a per-call property if present, else
// default to "01" per the Tungsten spec.
variant = this.getProperty("variant", "");
if (string.IsNullOrWhiteSpace(variant))
{
    variant = "01";
}

// Format: ABB-CCCCC-DD with 5-digit zero-padded sequence to match the
// existing 810-00001-01 / 333-00027-01 convention observed in real data.
string partNumber = string.Format("{0}-{1:D5}-{2}", abb, seqInt, variant);
this.setProperty("item_number", partNumber);
return this;

