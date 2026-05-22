// MCP_SetSequence -- Aras server-side Method (C#) invoked via OData action.
//
// Sets the current_value of a named Aras Sequence. Required because the
// Sequence ItemType uses the System Item permission family, blocking
// direct API writes. This Method does the UPDATE via inn.applySQL.
//
// Inputs (on the calling Item):
//   name           -- Sequence name (e.g. "Part_321")
//   current_value  -- integer (as a string, since Method properties round-trip as strings)
//
// Outputs:
//   result          -- "updated"
//   name, new_value -- echo
//
// Errors: returned as inn.newError(...).
//   - "Sequence not found"          -- name doesn't exist
//   - "current_value must be int"   -- non-integer input

Innovator inn = this.getInnovator();

string name = this.getProperty("name", "");
string valStr = this.getProperty("current_value", "");

if (string.IsNullOrWhiteSpace(name))
    return inn.newError("name is required");
if (string.IsNullOrWhiteSpace(valStr))
    return inn.newError("current_value is required");

int newValue;
if (!int.TryParse(valStr, out newValue))
    return inn.newError("current_value must be an integer: " + valStr);
if (newValue < 0)
    return inn.newError("current_value must be >= 0");

string nameEsc = name.Replace("'", "''");

// Confirm the Sequence exists first so the caller gets a clean error
// rather than a silent no-op UPDATE.
Item rExist = inn.applySQL(
    "SELECT TOP 1 id FROM innovator.[SEQUENCE] WHERE name = N'" + nameEsc + "' AND is_current='1'"
);
if (rExist.isError())
    return inn.newError("SQL failed (sequence lookup): " + rExist.getErrorString());
if (rExist.getItemCount() < 1)
    return inn.newError("Sequence not found: " + name);

Item rUpd = inn.applySQL(
    "UPDATE innovator.[SEQUENCE] SET current_value=" + newValue +
    " WHERE name = N'" + nameEsc + "' AND is_current='1'"
);
if (rUpd.isError())
    return inn.newError("SQL failed (sequence update): " + rUpd.getErrorString());

Item ret = inn.newItem();
ret.setProperty("result", "updated");
ret.setProperty("name", name);
ret.setProperty("new_value", newValue.ToString());
return ret;
