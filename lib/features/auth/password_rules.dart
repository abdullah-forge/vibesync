/// The password rules, said plainly. Keep the length in step with Supabase's
/// "Minimum password length" setting (supabase/SETUP.md).
const kMinPassword = 8;
const kMaxPassword = 72; // bcrypt reads no further

/// Passwords that show up first in every leaked list. Guessing them takes seconds.
const _common = {
  '12345678', '123456789', '1234567890', '11111111', '00000000', '88888888', '87654321', '12341234',
  '11223344', '12121212', '123123123', '1q2w3e4r', '1qaz2wsx', 'qwertyui', 'qwerty123', 'qwertyuiop',
  'asdfghjk', 'asdfasdf', 'zxcvbnm1', 'password', 'password1', 'password12', 'password123', 'passw0rd',
  'p@ssw0rd', 'iloveyou', 'iloveyou1', 'sunshine', 'princess', 'football', 'baseball', 'superman',
  'whatever', 'trustno1', 'abcd1234', 'abc12345', 'abcdefgh', 'letmein1', 'welcome1', 'welcome123',
  'admin123', 'administrator', 'monkey123', 'dragon123', 'master123', 'starwars', 'computer',
  'internet', 'michelle', 'jennifer', 'pakistan', 'pakistan1', 'pakistan123', 'lahore123', 'karachi123',
  'islamabad', 'cricket1', 'cricket123', 'allah786', 'muhammad', 'mohammad', 'bismillah', '786786786',
  'vibesync', 'vibesync1', 'vibesync123', 'music123', 'qwerty12', 'aaaaaaaa', 'asdf1234', 'zaq12wsx',
};

/// Null when the password is fine, otherwise one sentence saying what to change.
String? passwordProblem(String password, {String email = '', String username = ''}) {
  if (password.length < kMinPassword) return 'Use at least $kMinPassword characters for the password.';
  if (password.length > kMaxPassword) return 'Keep the password under $kMaxPassword characters.';
  final lower = password.toLowerCase();
  if (password.trim().isEmpty || RegExp(r'^(.)\1+$').hasMatch(password)) {
    return 'That password is too easy to guess.';
  }
  if (_common.contains(lower)) return 'That password is on every hacker\'s list. Pick another.';
  final name = email.split('@').first.toLowerCase();
  if (name.length >= 3 && lower.contains(name)) return 'Leave your email out of the password.';
  final user = username.trim().toLowerCase();
  if (user.length >= 3 && lower.contains(user)) return 'Leave your username out of the password.';
  return null;
}
