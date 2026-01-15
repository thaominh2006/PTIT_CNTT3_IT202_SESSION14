DROP DATABASE IF EXISTS social_network;
CREATE DATABASE social_network;
USE social_network;

CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(50) NOT NULL UNIQUE,
    total_posts INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE posts (
    post_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO users (username, total_posts) VALUES 
    ('nguyen_van_a', 0),
    ('le_thi_b', 0),
    ('tran_van_c', 0);

SELECT 'Database setup completed!' AS status;
SELECT * FROM users;


-- ============================================================================
-- TASK 1: VIẾT STORED PROCEDURE CƠ BẢN
-- ============================================================================

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_create_post_v1$$

CREATE PROCEDURE sp_create_post_v1(
    IN p_user_id INT,
    IN p_content TEXT
)
BEGIN
    IF p_content IS NULL OR TRIM(p_content) = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Nội dung bài viết không được để trống';
    END IF;

    START TRANSACTION;

    INSERT INTO posts (user_id, content)
    VALUES (p_user_id, p_content);
        UPDATE users
    SET total_posts = total_posts + 1
    WHERE user_id = p_user_id;

    COMMIT;

    SELECT 'Đăng bài thành công!' AS message;
END$$

DELIMITER ;


-- ============================================================================
-- TASK 2: BỔ SUNG XỬ LÝ LỖI VÀ ROLLBACK
-- ============================================================================

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_create_post$$

CREATE PROCEDURE sp_create_post(
    IN p_user_id INT,
    IN p_content TEXT
)
BEGIN
    DECLARE v_error_message TEXT;
    DECLARE v_error_code VARCHAR(10);
    DECLARE v_post_count INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            v_error_code = RETURNED_SQLSTATE,
            v_error_message = MESSAGE_TEXT;

        ROLLBACK;

        SELECT 
            '❌ LỖI' AS status,
            'Không thể đăng bài' AS message,
            CASE 
                WHEN v_error_code = '23000' THEN 'User không tồn tại trong hệ thống'
                WHEN v_error_code = '45000' THEN v_error_message
                ELSE CONCAT('Lỗi database: ', IFNULL(v_error_message, 'Không xác định'))
            END AS error_detail;
    END;
        IF p_content IS NULL OR TRIM(p_content) = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Nội dung bài viết không được để trống';
    END IF;
        IF LENGTH(p_content) > 10000 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Nội dung bài viết quá dài (tối đa 10,000 ký tự)';
    END IF;
        IF NOT EXISTS (SELECT 1 FROM users WHERE user_id = p_user_id) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'User không tồn tại trong hệ thống';
    END IF;
        START TRANSACTION;
        INSERT INTO posts (user_id, content)
    VALUES (p_user_id, p_content);
        UPDATE users
    SET total_posts = total_posts + 1
    WHERE user_id = p_user_id;
        COMMIT;
        SELECT total_posts INTO v_post_count
    FROM users
    WHERE user_id = p_user_id;
        SELECT 
        '✅ THÀNH CÔNG' AS status,
        'Đăng bài thành công!' AS message,
        p_user_id AS user_id,
        LAST_INSERT_ID() AS new_post_id,
        v_post_count AS total_posts_now;
END$$

DELIMITER ;

-- TASK 3: KIỂM THỬ
TRUNCATE TABLE posts;
UPDATE users SET total_posts = 0;

-- TEST CASE 1: HAPPY CASE - Đăng bài thành công

SELECT '=== TEST CASE 1: Happy Case ===' AS test_info;
SELECT user_id, username, total_posts FROM users WHERE username = 'nguyen_van_a';
CALL sp_create_post(1, 'Đây là bài viết đầu tiên về Transaction trong MySQL!');
SELECT user_id, username, total_posts FROM users WHERE username = 'nguyen_van_a';

SELECT post_id, user_id, LEFT(content, 50) AS content_preview 
FROM posts WHERE user_id = 1;

CALL sp_create_post(1, 'Bài viết thứ hai về ACID properties');
SELECT user_id, username, total_posts FROM users WHERE username = 'nguyen_van_a';

SELECT COUNT(*) AS total_posts FROM posts WHERE user_id = 1;

SELECT '=== TEST CASE 2: User không tồn tại ===' AS test_info;
SELECT COUNT(*) AS total_posts_before FROM posts;
SELECT user_id, username, total_posts FROM users;

CALL sp_create_post(9999, 'Bài viết của user không tồn tại');

SELECT COUNT(*) AS total_posts_after FROM posts;

SELECT user_id, username, total_posts FROM users;

SELECT 
    u.user_id,
    u.username,
    u.total_posts AS stored_count,
    COUNT(p.post_id) AS actual_count,
    CASE 
        WHEN u.total_posts = COUNT(p.post_id) THEN '✅ Nhất quán'
        ELSE '❌ KHÔNG nhất quán'
    END AS integrity_status
FROM users u
LEFT JOIN posts p ON u.user_id = p.user_id
GROUP BY u.user_id, u.username, u.total_posts;

SELECT '=== TEST CASE 3: Validation Errors ===' AS test_info;

CALL sp_create_post(1, NULL);

CALL sp_create_post(1, '');

CALL sp_create_post(1, '   ');
CALL sp_create_post(1, REPEAT('a', 10001));
SELECT 
    user_id,
    username,
    total_posts,
    CASE 
        WHEN total_posts = (SELECT COUNT(*) FROM posts WHERE posts.user_id = users.user_id)
        THEN '✅ Nhất quán'
        ELSE '❌ KHÔNG nhất quán'
    END AS status
FROM users;

SELECT '=== TEST CASE 4: Multiple Users ===' AS test_info;
CALL sp_create_post(2, 'Bài viết của le_thi_b về Stored Procedures');
CALL sp_create_post(3, 'Bài viết của tran_van_c về Error Handling');
CALL sp_create_post(2, 'Bài viết thứ hai của le_thi_b');

SELECT user_id, username, total_posts FROM users ORDER BY user_id;

SELECT 
    u.user_id,
    u.username,
    u.total_posts AS stored_count,
    COUNT(p.post_id) AS actual_count,
    CASE 
        WHEN u.total_posts = COUNT(p.post_id) THEN '✅ OK'
        ELSE '❌ ERROR'
    END AS integrity_check
FROM users u
LEFT JOIN posts p ON u.user_id = p.user_id
GROUP BY u.user_id, u.username, u.total_posts
ORDER BY u.user_id;

SELECT '=== TEST CASE 5: Stress Test ===' AS test_info;
CALL sp_create_post(1, 'Stress test bài 1');
CALL sp_create_post(1, 'Stress test bài 2');
CALL sp_create_post(1, 'Stress test bài 3');
CALL sp_create_post(1, 'Stress test bài 4');
CALL sp_create_post(1, 'Stress test bài 5');
CALL sp_create_post(1, 'Stress test bài 6');
CALL sp_create_post(1, 'Stress test bài 7');
CALL sp_create_post(1, 'Stress test bài 8');
CALL sp_create_post(1, 'Stress test bài 9');
CALL sp_create_post(1, 'Stress test bài 10');
SELECT user_id, username, total_posts FROM users WHERE user_id = 1;
SELECT COUNT(*) AS actual_posts FROM posts WHERE user_id = 1;

SELECT '=== BÁO CÁO TỔNG KẾT ===' AS report_title;
SELECT 
    (SELECT COUNT(*) FROM users) AS total_users,
    (SELECT COUNT(*) FROM posts) AS total_posts,
    (SELECT SUM(total_posts) FROM users) AS sum_stored_posts,
    CASE 
        WHEN (SELECT COUNT(*) FROM posts) = (SELECT SUM(total_posts) FROM users)
        THEN '✅ DỮ LIỆU NHẤT QUÁN'
        ELSE '❌ DỮ LIỆU KHÔNG NHẤT QUÁN'
    END AS final_integrity_check;
SELECT 
    u.user_id,
    u.username,
    u.total_posts AS stored_count,
    COUNT(p.post_id) AS actual_count,
    CASE 
        WHEN u.total_posts = COUNT(p.post_id) THEN '✅ OK'
        ELSE '❌ ERROR'
    END AS status
FROM users u
LEFT JOIN posts p ON u.user_id = p.user_id
GROUP BY u.user_id, u.username, u.total_posts
ORDER BY u.user_id;
SELECT 
    p.post_id,
    p.user_id,
    u.username,
    LEFT(p.content, 60) AS content_preview,
    p.created_at
FROM posts p
JOIN users u ON p.user_id = u.user_id
ORDER BY p.created_at DESC
LIMIT 10;
DELIMITER $

DROP PROCEDURE IF EXISTS verify_data_integrity$

CREATE PROCEDURE verify_data_integrity()
BEGIN
    DECLARE v_total_users INT;
    DECLARE v_consistent_users INT;

    SELECT '=== KIỂM TRA TÍNH TOÀN VẸN DỮ LIỆU ===' AS title;
        SELECT 
        u.user_id,
        u.username,
        u.total_posts AS stored_count,
        COUNT(p.post_id) AS actual_count,
        ABS(u.total_posts - COUNT(p.post_id)) AS difference,
        CASE 
            WHEN u.total_posts = COUNT(p.post_id) THEN '✅ Nhất quán'
            WHEN u.total_posts > COUNT(p.post_id) THEN '⚠️ stored > actual'
            ELSE '⚠️ stored < actual'
        END AS status
    FROM users u
    LEFT JOIN posts p ON u.user_id = p.user_id
    GROUP BY u.user_id, u.username, u.total_posts
    ORDER BY u.user_id;
        SELECT COUNT(DISTINCT user_id) INTO v_total_users FROM users;
        SELECT COUNT(*) INTO v_consistent_users
    FROM (
        SELECT u.user_id
        FROM users u
        LEFT JOIN posts p ON u.user_id = p.user_id
        GROUP BY u.user_id, u.total_posts
        HAVING u.total_posts = COUNT(p.post_id)
    ) AS consistent_check;
        SELECT 
        CASE 
            WHEN v_total_users = v_consistent_users
            THEN '✅ TẤT CẢ USER NHẤT QUÁN'
            ELSE CONCAT('❌ CÓ ', v_total_users - v_consistent_users, ' USER KHÔNG NHẤT QUÁN')
        END AS overall_status,
        v_consistent_users AS consistent_users,
        v_total_users AS total_users;
END$

DELIMITER ;
CALL verify_data_integrity();