// MCP_DeleteUser -- Aras server-side Method (C#) invoked via OData action.
//
// Purpose: Delete a User and its alias Identity / ALIAS row / MEMBER rows.
// Required because the Identity, Member, and User ItemTypes share the
// "System Item" permission which blocks API writes (Aras has an internal
// hook for User edits but not for deletes via the OData layer in a way
// our service identity can use). This Method does the deletion via
// inn.applySQL, which bypasses Aras ACCESS at the call site.
//
// Inputs (on the calling Item's properties):
//   login_name -- the User's login_name
//
// Outputs:
//   result    -- "deleted" or an error Item
//   login_name, user_id, alias_id  (for audit trail)
//
// Note: Aras applySQL doesn't reliably surface @@ROWCOUNT for multi-statement
// batches, so we don't try to report per-table row counts. Caller can
// verify via a follow-up GET on the user_id if needed.
//
// Safety guards:
// - Refuses to delete system users (admin, root, mcp-service, etc.)
//   regardless of caller. Use direct SQL if you genuinely need to remove one.
// - login_name has embedded single quotes doubled before SQL interpolation.
//
// Install via aras-methods/install.ps1. Execution restricted to
// Innovator Admin via execution_allowed_to.

Innovator inn = this.getInnovator();

string loginName = this.getProperty("login_name", "");
if (string.IsNullOrWhiteSpace(loginName))
{
    return inn.newError("login_name is required");
}

// Deny system users. The bootstrap admin and service identities are not
// deletable through this path; if you genuinely need to remove one, use
// direct SQL on the host.
string ln = loginName.ToLowerInvariant();
string[] denied = new string[] {
    "admin", "root", "mcp-service", "vadmin",
    "authadmin", "clientadmin", "jobagentuser",
    "innovator",
};
foreach (string d in denied)
{
    if (ln == d)
    {
        return inn.newError("Refusing to delete system/service user: " + loginName);
    }
}

string lnEsc = loginName.Replace("'", "''");

// 1. Resolve user_id
Item rUser = inn.applySQL("SELECT TOP 1 id FROM innovator.[USER] WHERE login_name = N'" + lnEsc + "' AND is_current='1'");
if (rUser.isError()) return inn.newError("SQL failed (user lookup): " + rUser.getErrorString());
if (rUser.getItemCount() < 1) return inn.newError("User not found: " + loginName);
string userId = rUser.getProperty("id", "");

// 2. Resolve alias_id (may be missing for some bootstrap state; treat as soft-skip)
Item rAlias = inn.applySQL("SELECT TOP 1 related_id AS alias_id FROM innovator.[ALIAS] WHERE source_id = '" + userId + "' AND is_current='1'");
if (rAlias.isError()) return inn.newError("SQL failed (alias lookup): " + rAlias.getErrorString());
string aliasId = "";
if (rAlias.getItemCount() >= 1)
{
    aliasId = rAlias.getProperty("alias_id", "");
}

// 3. Delete MEMBER rows where this alias is the related_id (its group memberships)
if (!string.IsNullOrEmpty(aliasId))
{
    Item rMem = inn.applySQL("DELETE FROM innovator.[MEMBER] WHERE related_id='" + aliasId + "'");
    if (rMem.isError()) return inn.newError("SQL failed (member delete): " + rMem.getErrorString());
}

// 4. Delete ALIAS rows for this user
Item rA = inn.applySQL("DELETE FROM innovator.[ALIAS] WHERE source_id='" + userId + "'");
if (rA.isError()) return inn.newError("SQL failed (alias delete): " + rA.getErrorString());

// 5. Delete the alias IDENTITY row
if (!string.IsNullOrEmpty(aliasId))
{
    Item rI = inn.applySQL("DELETE FROM innovator.[IDENTITY] WHERE id='" + aliasId + "'");
    if (rI.isError()) return inn.newError("SQL failed (identity delete): " + rI.getErrorString());
}

// 6. Delete the USER row
Item rU = inn.applySQL("DELETE FROM innovator.[USER] WHERE id='" + userId + "'");
if (rU.isError()) return inn.newError("SQL failed (user delete): " + rU.getErrorString());

Item ret = inn.newItem();
ret.setProperty("result", "deleted");
ret.setProperty("login_name", loginName);
ret.setProperty("user_id", userId);
ret.setProperty("alias_id", aliasId);
return ret;
