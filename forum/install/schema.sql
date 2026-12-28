-- Forum von Hijacked Ship, Datenbankschema (MySQL 8 / MariaDB 10.4+)
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS usergroups (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(60) NOT NULL,
  is_admin TINYINT(1) NOT NULL DEFAULT 0,
  is_supermod TINYINT(1) NOT NULL DEFAULT 0,
  is_moderator TINYINT(1) NOT NULL DEFAULT 0,
  can_post TINYINT(1) NOT NULL DEFAULT 1,
  is_banned TINYINT(1) NOT NULL DEFAULT 0,
  name_color VARCHAR(7) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS ranks (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(60) NOT NULL,
  min_posts INT UNSIGNED NOT NULL DEFAULT 0,
  stars TINYINT UNSIGNED NOT NULL DEFAULT 0,
  is_manual TINYINT(1) NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS users (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(32) NOT NULL,
  email VARCHAR(190) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  group_id INT UNSIGNED NOT NULL,
  rank_id INT UNSIGNED NULL,
  custom_title VARCHAR(60) NULL,
  post_count INT UNSIGNED NOT NULL DEFAULT 0,
  status ENUM('active','pending_email','pending_admin','banned') NOT NULL DEFAULT 'active',
  activation_token CHAR(64) NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_active_at DATETIME NULL,
  UNIQUE KEY uq_username (username),
  UNIQUE KEY uq_email (email),
  KEY idx_last_active (last_active_at),
  CONSTRAINT fk_users_group FOREIGN KEY (group_id) REFERENCES usergroups(id),
  CONSTRAINT fk_users_rank FOREIGN KEY (rank_id) REFERENCES ranks(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Profilbilder (verkleinertes JPEG, direkt in der Datenbank)
CREATE TABLE IF NOT EXISTS avatars (
  user_id INT UNSIGNED NOT NULL PRIMARY KEY,
  bild MEDIUMBLOB NOT NULL,
  geaendert INT UNSIGNED NOT NULL,
  CONSTRAINT fk_avatars_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Private Nachrichten: Unterhaltung zwischen zwei Mitgliedern (user_a < user_b)
CREATE TABLE IF NOT EXISTS pm_conversations (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  user_a INT UNSIGNED NOT NULL,
  user_b INT UNSIGNED NOT NULL,
  last_message_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_message_id INT UNSIGNED NOT NULL DEFAULT 0,
  read_a INT UNSIGNED NOT NULL DEFAULT 0, read_b INT UNSIGNED NOT NULL DEFAULT 0,
  hidden_a INT UNSIGNED NOT NULL DEFAULT 0, hidden_b INT UNSIGNED NOT NULL DEFAULT 0,
  UNIQUE KEY uq_pm_pair (user_a, user_b),
  KEY idx_pm_b (user_b),
  CONSTRAINT fk_pm_a FOREIGN KEY (user_a) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_pm_b FOREIGN KEY (user_b) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pm_messages (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  conversation_id INT UNSIGNED NOT NULL,
  sender_id INT UNSIGNED NOT NULL,
  body MEDIUMTEXT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_pm_conv (conversation_id, id),
  KEY idx_pm_sender (sender_id, created_at),
  CONSTRAINT fk_pmm_conv FOREIGN KEY (conversation_id) REFERENCES pm_conversations(id) ON DELETE CASCADE,
  CONSTRAINT fk_pmm_sender FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Rechte der Team-Gruppen (Super-Moderatoren, Moderatoren)
CREATE TABLE IF NOT EXISTS group_permissions (
  group_id INT UNSIGNED NOT NULL,
  permission VARCHAR(40) NOT NULL,
  allowed TINYINT(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (group_id, permission),
  CONSTRAINT fk_gp_group FOREIGN KEY (group_id) REFERENCES usergroups(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS categories (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(120) NOT NULL,
  description VARCHAR(255) NOT NULL DEFAULT '',
  sort_order INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS forums (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  category_id INT UNSIGNED NOT NULL,
  parent_id INT UNSIGNED NULL,
  title VARCHAR(120) NOT NULL,
  description VARCHAR(255) NOT NULL DEFAULT '',
  sort_order INT NOT NULL DEFAULT 0,
  visibility ENUM('all','members','staff') NOT NULL DEFAULT 'all',
  allow_threads TINYINT(1) NOT NULL DEFAULT 1,
  moderate_posts TINYINT(1) NOT NULL DEFAULT 0,
  thread_count INT UNSIGNED NOT NULL DEFAULT 0,
  post_count INT UNSIGNED NOT NULL DEFAULT 0,
  last_post_id INT UNSIGNED NULL,
  CONSTRAINT fk_forums_cat FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE CASCADE,
  CONSTRAINT fk_forums_parent FOREIGN KEY (parent_id) REFERENCES forums(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS forum_moderators (
  forum_id INT UNSIGNED NOT NULL,
  user_id INT UNSIGNED NOT NULL,
  PRIMARY KEY (forum_id, user_id),
  CONSTRAINT fk_fm_forum FOREIGN KEY (forum_id) REFERENCES forums(id) ON DELETE CASCADE,
  CONSTRAINT fk_fm_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS threads (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  forum_id INT UNSIGNED NOT NULL,
  user_id INT UNSIGNED NOT NULL,
  title VARCHAR(160) NOT NULL,
  is_pinned TINYINT(1) NOT NULL DEFAULT 0,
  is_closed TINYINT(1) NOT NULL DEFAULT 0,
  reply_count INT UNSIGNED NOT NULL DEFAULT 0,
  view_count INT UNSIGNED NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_post_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_post_user_id INT UNSIGNED NULL,
  KEY idx_forum_last (forum_id, is_pinned, last_post_at),
  CONSTRAINT fk_threads_forum FOREIGN KEY (forum_id) REFERENCES forums(id) ON DELETE CASCADE,
  CONSTRAINT fk_threads_user FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS posts (
  id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  thread_id INT UNSIGNED NOT NULL,
  user_id INT UNSIGNED NOT NULL,
  body MEDIUMTEXT NOT NULL,
  ip VARCHAR(45) NULL,
  is_approved TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  edited_at DATETIME NULL,
  KEY idx_thread (thread_id, id),
  CONSTRAINT fk_posts_thread FOREIGN KEY (thread_id) REFERENCES threads(id) ON DELETE CASCADE,
  CONSTRAINT fk_posts_user FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS settings (
  name VARCHAR(60) PRIMARY KEY,
  value TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Grunddaten
INSERT INTO usergroups (id, title, is_admin, is_supermod, is_moderator, can_post, is_banned, name_color) VALUES
 (1, 'Administratoren', 1, 1, 1, 1, 0, '#B42318'),
 (2, 'Super-Moderatoren', 0, 1, 1, 1, 0, '#15803D'),
 (3, 'Moderatoren', 0, 0, 1, 1, 0, '#15803D'),
 (4, 'Registrierte Benutzer', 0, 0, 0, 1, 0, NULL),
 (5, 'Wartet auf Freischaltung', 0, 0, 0, 0, 0, NULL),
 (6, 'Gesperrt', 0, 0, 0, 0, 1, NULL);

INSERT INTO group_permissions (group_id, permission, allowed) VALUES
 (2,'edit_posts',1),(2,'delete_posts',1),(2,'move_threads',1),(2,'close_pin',1),(2,'approve_posts',1),(2,'warn_users',1),(2,'ban_users',1),(2,'view_ips',1),(2,'all_forums',1),
 (3,'edit_posts',1),(3,'delete_posts',1),(3,'move_threads',1),(3,'close_pin',1),(3,'approve_posts',1),(3,'warn_users',1),(3,'ban_users',0),(3,'view_ips',0),(3,'all_forums',0);

INSERT INTO ranks (title, min_posts, stars, is_manual) VALUES
 ('Neuling', 0, 1, 0), ('Mitglied', 50, 2, 0), ('Stammgast', 250, 3, 0),
 ('Erfahrenes Mitglied', 1000, 4, 0), ('Urgestein', 5000, 5, 0);

INSERT INTO settings (name, value) VALUES
 ('board_name', 'Hijacked Ship'),
 ('board_description', 'Das Forum zum Spiel'),
 ('allow_registration', '1'),
 ('require_email_verification', '0'),
 ('approval_mode', 'auto'),
 ('username_min', '3'),
 ('username_max', '24'),
 ('posts_per_page', '15'),
 ('threads_per_page', '25'),
 ('custom_title_min_posts', '250'),
 ('default_theme', 'light');

INSERT INTO categories (id, title, description, sort_order) VALUES
 (1, 'Das Spiel', 'Neuigkeiten, Fehler und Ideen', 1),
 (2, 'An Bord', 'Mannschaften und alles andere', 2);
INSERT INTO forums (category_id, title, description, sort_order) VALUES
 (1, 'Ankündigungen', 'Neue Versionen und wichtige Hinweise.', 1),
 (1, 'Fehler melden', 'Etwas geht nicht? Beschreib, was du getan hast und was passiert ist.', 2),
 (1, 'Verbesserungsvorschläge', 'Deine Ideen für das Spiel.', 3),
 (2, 'Mannschaft gesucht', 'Finde Leute für dein Bündnis.', 1),
 (2, 'Off-Topic', 'Plaudern über alles, was sonst nirgends passt.', 2);
