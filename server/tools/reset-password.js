//   node tools/reset-password.js someone@example.com newpassword
import { openDb } from '../src/db.js';
import { hashPassword } from '../src/auth.js';

const [email, password] = process.argv.slice(2);
if (!email || (password ?? '').length < 8) {
  console.error('Usage: node tools/reset-password.js EMAIL NEW_PASSWORD (at least 8 characters)');
  process.exit(1);
}
const db = openDb(process.env.DB_PATH || 'data/awnak.db');
const user = db.get('SELECT id FROM users WHERE email = ?', email.toLowerCase());
if (!user) {
  console.error('No account with that email');
  process.exit(1);
}
db.run('UPDATE users SET password = ? WHERE id = ?', await hashPassword(password), user.id);
db.run('DELETE FROM sessions WHERE user_id = ?', user.id);
console.log('Password changed and all phones signed out');
