const crypto = require('crypto');
const prisma = require('../services/prismaClient');

function hashPassword(plainPassword) {
  return crypto
    .createHash('sha256')
    .update(String(plainPassword || ''), 'utf8')
    .digest('hex');
}

async function main() {
  // Test users for local development only.
  const users = [
    {
      username: 'admin_ref',
      email: 'admin.ref@test.local',
      fullName: 'Admin Reference',
      role: 'ADMIN',
      department: 'QUALITY',
      plainPassword: 'AdminRef#2026'
    },
    {
      username: 'qa_user',
      email: 'qa.user@test.local',
      fullName: 'QA User',
      role: 'USER',
      department: 'PRODUCTION',
      plainPassword: 'QaUser#2026'
    },
    {
      username: 'tech_maint',
      email: 'tech.maint@test.local',
      fullName: 'Maintenance Tech',
      role: 'USER',
      department: 'MAINTENANCE',
      plainPassword: 'Maint#2026'
    }
  ];

  const results = [];

  for (const user of users) {
    const passwordHash = hashPassword(user.plainPassword);
    const sql = `
      INSERT INTO "User" ("username", "email", "passwordHash", "fullName", "role", "department", "isActive", "createdAt", "updatedAt")
      VALUES ($1, $2, $3, $4, $5, $6, TRUE, NOW(), NOW())
      ON CONFLICT ("email")
      DO UPDATE SET
        "username" = EXCLUDED."username",
        "passwordHash" = EXCLUDED."passwordHash",
        "fullName" = EXCLUDED."fullName",
        "role" = EXCLUDED."role",
        "department" = EXCLUDED."department",
        "isActive" = TRUE,
        "updatedAt" = NOW();
    `;

    await prisma.$executeRawUnsafe(
      sql,
      user.username,
      user.email,
      passwordHash,
      user.fullName,
      user.role,
      user.department
    );

    const foundRows = await prisma.$queryRawUnsafe(
      'SELECT id, username, email, role, department FROM "User" WHERE email = $1 LIMIT 1',
      user.email
    );
    const upserted = Array.isArray(foundRows) ? foundRows[0] : null;
    if (!upserted) continue;

    results.push({
      ...upserted,
      plainPassword: user.plainPassword
    });
  }

  console.log(JSON.stringify({
    message: 'Users seeded successfully',
    users: results
  }, null, 2));
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
