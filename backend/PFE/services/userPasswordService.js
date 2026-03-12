const crypto = require('crypto');
const prisma = require('./prismaClient');

function hashPassword(plainPassword) {
  return crypto
    .createHash('sha256')
    .update(String(plainPassword || ''), 'utf8')
    .digest('hex');
}

async function verifyReferencePassword(plainPassword) {
  const password = String(plainPassword || '').trim();
  if (!password) {
    return { authorized: false, user: null };
  }

  const passwordHash = hashPassword(password);
  const rows = await prisma.$queryRawUnsafe(
    'SELECT id, username, email, role, department FROM "User" WHERE "isActive" = TRUE AND "passwordHash" = $1 ORDER BY id ASC LIMIT 1',
    passwordHash
  );

  const user = Array.isArray(rows) && rows.length > 0 ? rows[0] : null;
  return {
    authorized: Boolean(user),
    user
  };
}

async function verifyTechnicianCredentials(matricule, plainPassword) {
  const normalizedMatricule = String(matricule || '').trim();
  const password = String(plainPassword || '').trim();
  if (!normalizedMatricule || !password) {
    return { authorized: false, user: null };
  }

  const passwordHash = hashPassword(password);
  const rows = await prisma.$queryRawUnsafe(
    `SELECT id, username, email, "fullName", role, department
     FROM "User"
     WHERE "isActive" = TRUE
       AND username = $1
       AND "passwordHash" = $2
     ORDER BY id ASC
     LIMIT 1`,
    normalizedMatricule,
    passwordHash
  );

  const user = Array.isArray(rows) && rows.length > 0 ? rows[0] : null;
  return {
    authorized: Boolean(user),
    user
  };
}

module.exports = {
  verifyReferencePassword,
  verifyTechnicianCredentials
};
