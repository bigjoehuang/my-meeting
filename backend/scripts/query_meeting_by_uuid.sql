-- 通过 UUID 查询会议的数字 ID
-- 使用方法：psql -d meeting_db -f query_meeting_by_uuid.sql
-- 或者：psql -d meeting_db -c "SELECT id, meeting_id, title FROM meetings WHERE meeting_id = '51a8c4e0-da11-4eab-8b4f-d0b105dfcc93';"

-- 查询指定 UUID 的会议信息
SELECT 
    id,
    meeting_id,
    title,
    description,
    host_user_id,
    max_participants,
    created_at
FROM meetings 
WHERE meeting_id = '51a8c4e0-da11-4eab-8b4f-d0b105dfcc93';

-- 如果需要查询所有会议（用于调试）
-- SELECT id, meeting_id, title, created_at FROM meetings ORDER BY created_at DESC LIMIT 10;

