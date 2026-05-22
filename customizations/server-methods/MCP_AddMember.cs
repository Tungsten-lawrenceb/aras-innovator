// MCP_AddMember -- Aras server-side Method (C#) invoked via OData action.
//
// Purpose: Add a User (via its alias Identity) as a Member of a group
// Identity. Direct POSTs to the Member ItemType return 500 because of
// the "System Item" permission. This Method bypasses that by running
// the inserts through inn.applySQL, which doesn't apply Aras ACCESS
// rules at the call site.
//
// Inputs (on the calling Item's properties):
//   login_name     -- the User's login_name
//   identity_name  -- the target group Identity name
//
// Outputs:
//   result      -- "added" or "already_member"
//   member_id, group_id, alias_id, login_name, identity_name
//
// Errors via inn.newError(...).
//
// Aras IOM gotcha: when applySQL returns ZERO rows, calling getProperty
// on the result throws "Not a single item" (the default-value argument
// does NOT save you). Always guard with getItemCount() first.
//
// Install via aras-methods/install.ps1. Execution restricted to
// Innovator Admin via the Method's execution_allowed_to.

Innovator inn = this.getInnovator();

string loginName = this.getProperty("login_name", "");
string identityName = this.getProperty("identity_name", "");

if (string.IsNullOrWhiteSpace(loginName) || string.IsNullOrWhiteSpace(identityName))
{
    return inn.newError("login_name and identity_name are both required");
}

string callerId = inn.getUserID();
if (string.IsNullOrEmpty(callerId) || callerId.Length != 32)
{
    return inn.newError("Caller id has unexpected shape; refusing to write");
}

string lnEsc = loginName.Replace("'", "''");
string inEsc = identityName.Replace("'", "''");

// 1. User by login_name
Item rUser = inn.applySQL("SELECT TOP 1 id FROM innovator.[USER] WHERE login_name = N'" + lnEsc + "' AND is_current='1'");
if (rUser.isError()) return inn.newError("SQL failed (user lookup): " + rUser.getErrorString());
if (rUser.getItemCount() < 1) return inn.newError("User not found: " + loginName);
string userId = rUser.getProperty("id", "");

// 2. Alias Identity via Alias relationship
Item rAlias = inn.applySQL("SELECT TOP 1 related_id AS alias_id FROM innovator.[ALIAS] WHERE source_id = '" + userId + "' AND is_current='1'");
if (rAlias.isError()) return inn.newError("SQL failed (alias lookup): " + rAlias.getErrorString());
if (rAlias.getItemCount() < 1) return inn.newError("No alias Identity for user: " + loginName);
string aliasId = rAlias.getProperty("alias_id", "");

// 3. Group Identity by name
Item rGroup = inn.applySQL("SELECT TOP 1 id FROM innovator.[IDENTITY] WHERE name = N'" + inEsc + "' AND is_current='1'");
if (rGroup.isError()) return inn.newError("SQL failed (identity lookup): " + rGroup.getErrorString());
if (rGroup.getItemCount() < 1) return inn.newError("Identity not found: " + identityName);
string groupId = rGroup.getProperty("id", "");

// 4. Existing Member check (idempotent). Zero rows is the common case
// and must NOT throw -- guard with getItemCount() before getProperty.
Item rExist = inn.applySQL("SELECT TOP 1 id FROM innovator.[MEMBER] WHERE source_id='" + groupId + "' AND related_id='" + aliasId + "' AND is_current='1'");
if (rExist.isError()) return inn.newError("SQL failed (existing-member check): " + rExist.getErrorString());

Item ret = inn.newItem();
ret.setProperty("login_name", loginName);
ret.setProperty("identity_name", identityName);
ret.setProperty("group_id", groupId);
ret.setProperty("alias_id", aliasId);

if (rExist.getItemCount() >= 1)
{
    ret.setProperty("result", "already_member");
    ret.setProperty("member_id", rExist.getProperty("id", ""));
    return ret;
}

// 5. Insert the Member row.
string newMemberId = System.Guid.NewGuid().ToString("N").ToUpperInvariant();
string insertSql = ""
    + "INSERT INTO innovator.[MEMBER] "
    + "(id, config_id, source_id, related_id, permission_id, "
    + "is_current, is_released, generation, major_rev, "
    + "created_on, modified_on, created_by_id, modified_by_id) "
    + "VALUES ('" + newMemberId + "', '" + newMemberId + "', '" + groupId + "', '" + aliasId + "', NULL, "
    + "'1', '1', 1, 'A', "
    + "GETUTCDATE(), GETUTCDATE(), '" + callerId + "', '" + callerId + "')";

Item rIns = inn.applySQL(insertSql);
if (rIns.isError()) return inn.newError("SQL failed (member insert): " + rIns.getErrorString());

ret.setProperty("result", "added");
ret.setProperty("member_id", newMemberId);
return ret;
