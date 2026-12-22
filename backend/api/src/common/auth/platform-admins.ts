/**
 * Platform admins come from deployment config, never from the database.
 *
 * PLATFORM_ADMIN_USER_IDS is a comma-separated list of app_user ids. Keeping
 * it out of the database means no API call, bug or SQL injection can grant
 * admin power: changing who is an admin needs access to the deployment.
 *
 * Fails closed: unset or empty means nobody is an admin.
 */

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function parsePlatformAdmins(raw: string | undefined): ReadonlySet<string> {
  const ids = (raw ?? '')
    .split(',')
    .map((part) => part.trim().toLowerCase())
    .filter((part) => UUID.test(part));
  return new Set(ids);
}

export function isPlatformAdmin(admins: ReadonlySet<string>, userId: string): boolean {
  return admins.has(userId.toLowerCase());
}
