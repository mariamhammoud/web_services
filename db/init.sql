-- MariaDB initialization script for WordPress
-- This script creates the WordPress database and user

-- Create the WordPress database
CREATE DATABASE IF NOT EXISTS wordpress
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

-- Create the WordPress user and grant privileges
CREATE USER IF NOT EXISTS 'wpuser'@'%' IDENTIFIED BY 'wpuser';

-- Grant all privileges on the wordpress database to the wpuser
GRANT ALL PRIVILEGES ON wordpress.* TO 'wpuser'@'%';

-- Grant additional privileges for WordPress functionality
GRANT CREATE, ALTER, DROP, INSERT, UPDATE, DELETE, SELECT, REFERENCES, RELOAD
    ON wordpress.* TO 'wpuser'@'%';

-- Flush privileges to ensure changes take effect
FLUSH PRIVILEGES;

-- Optional: Create a test table to verify the database is working
USE wordpress;
CREATE TABLE IF NOT EXISTS wp_test_connection (
    id INT AUTO_INCREMENT PRIMARY KEY,
    test_message VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO wp_test_connection (test_message) VALUES ('Database initialized successfully')
    ON DUPLICATE KEY UPDATE test_message = 'Database initialized successfully';