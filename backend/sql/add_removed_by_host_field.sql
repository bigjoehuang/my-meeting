-- 迁移脚本：添加 removed_by_host 字段到 meeting_participants 表
-- 用于区分用户主动离开会议还是被主持人移除
-- 执行时间：2024

-- 添加 removed_by_host 字段
ALTER TABLE meeting_participants 
ADD COLUMN removed_by_host BOOLEAN DEFAULT FALSE COMMENT '是否被主持人移除，TRUE表示被移除，FALSE表示主动离开';

-- 为现有数据设置默认值（所有现有记录都是主动离开）
UPDATE meeting_participants 
SET removed_by_host = FALSE 
WHERE removed_by_host IS NULL;

-- 添加索引以优化查询（如果需要根据 removed_by_host 查询）
-- 注意：由于该字段通常与 is_active 一起使用，现有索引 idx_participants_active 可能已足够
-- 如果需要单独查询 removed_by_host，可以添加以下索引：
-- CREATE INDEX idx_participants_removed_by_host ON meeting_participants(removed_by_host);







