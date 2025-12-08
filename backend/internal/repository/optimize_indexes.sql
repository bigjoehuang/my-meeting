-- Database Index Optimization Script
-- This script creates indexes to optimize the GetParticipantsWithUsers JOIN query
-- Run this script to ensure optimal query performance

-- Index on meeting_participants for filtering by meeting_id and is_active
-- This index is critical for the JOIN query performance
CREATE INDEX IF NOT EXISTS idx_meeting_participants_meeting_active 
ON meeting_participants(meeting_id, is_active) 
WHERE is_active = true;

-- Index on meeting_participants for join_time ordering
-- This helps with ORDER BY join_time in the query
CREATE INDEX IF NOT EXISTS idx_meeting_participants_join_time 
ON meeting_participants(join_time);

-- Composite index for the JOIN query (meeting_id, is_active, join_time)
-- This covers the WHERE and ORDER BY clauses
CREATE INDEX IF NOT EXISTS idx_meeting_participants_meeting_active_join_time 
ON meeting_participants(meeting_id, is_active, join_time) 
WHERE is_active = true;

-- Index on users.id for JOIN performance (usually already exists as PRIMARY KEY, but ensure it's there)
-- This is typically already indexed as PRIMARY KEY, but we list it for completeness

-- Index on meeting_participants.user_id for JOIN with users table
-- This helps with the INNER JOIN performance
CREATE INDEX IF NOT EXISTS idx_meeting_participants_user_id 
ON meeting_participants(user_id);

-- Verify indexes exist (run this to check)
-- SELECT 
--     schemaname,
--     tablename,
--     indexname,
--     indexdef
-- FROM pg_indexes
-- WHERE tablename IN ('meeting_participants', 'users')
-- ORDER BY tablename, indexname;












