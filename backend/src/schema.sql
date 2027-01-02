CREATE TABLE IF NOT EXISTS rh_state (
 id TINYINT PRIMARY KEY, revision BIGINT UNSIGNED NOT NULL DEFAULT 1, office JSON NULL,
 registered BOOLEAN NOT NULL DEFAULT false, used_bytes BIGINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB;
INSERT IGNORE INTO rh_state(id) VALUES(1);

CREATE TABLE IF NOT EXISTS rh_users (
 id CHAR(36) PRIMARY KEY, role ENUM('hrd','employee') NOT NULL, nik VARCHAR(32) UNIQUE NOT NULL,
 email VARCHAR(190) UNIQUE NOT NULL, display_name VARCHAR(120) NOT NULL,
 active BOOLEAN NOT NULL, password_hash VARCHAR(180) NOT NULL, profile JSON,
 created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
 INDEX (role,active)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_sessions (
 access_hash BINARY(32) PRIMARY KEY, refresh_hash BINARY(32) UNIQUE NOT NULL,
 uid CHAR(36) NOT NULL, valid_until BIGINT NOT NULL, renew_until BIGINT NOT NULL,
 FOREIGN KEY(uid) REFERENCES rh_users(id), INDEX(renew_until)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_hrd_requests (
 id CHAR(36) PRIMARY KEY, nik VARCHAR(32) UNIQUE NOT NULL, email VARCHAR(190) UNIQUE NOT NULL,
 display_name VARCHAR(120) NOT NULL, password_hash VARCHAR(180) NOT NULL,
 submitted BIGINT NOT NULL, expires BIGINT NOT NULL, INDEX (expires)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_commands (
 uid CHAR(36) NOT NULL, request_id CHAR(36) NOT NULL, action VARCHAR(40) NOT NULL, expires BIGINT NOT NULL,
 PRIMARY KEY(uid,request_id), INDEX(expires)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS rh_shifts (
 id CHAR(36) PRIMARY KEY, shift_name VARCHAR(50) NOT NULL UNIQUE, payload JSON NOT NULL
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_roster (
 employee CHAR(36) NOT NULL, day DATE NOT NULL, shift_id CHAR(36) NOT NULL,
 PRIMARY KEY(employee,day), INDEX(day), FOREIGN KEY(employee) REFERENCES rh_users(id),
 FOREIGN KEY(shift_id) REFERENCES rh_shifts(id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_attendance (
 employee CHAR(36) NOT NULL, day DATE NOT NULL, payload JSON NOT NULL,
 PRIMARY KEY(employee,day), INDEX(day), FOREIGN KEY(employee) REFERENCES rh_users(id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_leave (
 id CHAR(36) PRIMARY KEY, employee CHAR(36) NOT NULL, start_day DATE NOT NULL, end_day DATE NOT NULL,
 status ENUM('pending','approved','rejected') NOT NULL, payload JSON NOT NULL,
 INDEX(employee,end_day), INDEX(status,end_day), FOREIGN KEY(employee) REFERENCES rh_users(id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_news (
 id CHAR(36) PRIMARY KEY, start_day DATE NOT NULL, end_day DATE NOT NULL, payload JSON NOT NULL,
 created_at TIMESTAMP(3) DEFAULT CURRENT_TIMESTAMP(3), INDEX(created_at)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_reads (
 uid CHAR(36) NOT NULL, news CHAR(36) NOT NULL,
 PRIMARY KEY(uid,news), FOREIGN KEY(news) REFERENCES rh_news(id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_files (
 id VARCHAR(42) PRIMARY KEY, owner_id CHAR(36) NOT NULL, news CHAR(36),
 mime VARCHAR(24) NOT NULL, content MEDIUMBLOB NOT NULL,
 created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, INDEX(owner_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_slips (
 employee CHAR(36) NOT NULL, period CHAR(7) NOT NULL, payload JSON NOT NULL,
 PRIMARY KEY(employee,period), INDEX(period), FOREIGN KEY(employee) REFERENCES rh_users(id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS rh_kpi (
 employee CHAR(36) NOT NULL, period CHAR(7) NOT NULL, reviewer CHAR(36) NOT NULL, payload JSON NOT NULL,
 PRIMARY KEY(employee,period), INDEX(period), FOREIGN KEY(employee) REFERENCES rh_users(id),
 FOREIGN KEY(reviewer) REFERENCES rh_users(id)
) ENGINE=InnoDB;
