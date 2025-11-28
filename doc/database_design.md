# 数据库设计文档

## 1. 概述

本文档详细描述了会议软件系统的数据库设计方案，包括表结构设计、字段说明、索引策略等内容。数据库采用PostgreSQL关系型数据库管理系统。

## 2. 数据库表结构设计

### 2.1 用户表 (users)

存储系统用户的基本信息。

```sql
CREATE TABLE users (
    id BIGSERIAL PRIMARY KEY,
    username VARCHAR(50) UNIQUE NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    nickname VARCHAR(100),
    avatar_url TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    last_login_at TIMESTAMP,
    is_active BOOLEAN DEFAULT true
);
```

**字段说明：**
- `id`: 用户唯一标识符，主键，自增
- `username`: 用户名，唯一，用于登录
- `email`: 邮箱地址，唯一，用于登录和通知
- `password_hash`: 密码哈希值，不存储明文密码
- `nickname`: 用户昵称，用于显示
- `avatar_url`: 用户头像URL
- `created_at`: 创建时间
- `updated_at`: 更新时间
- `last_login_at`: 最后登录时间
- `is_active`: 用户是否激活

### 2.2 会议表 (meetings)

存储会议基本信息。

```sql
CREATE TABLE meetings (
    id BIGSERIAL PRIMARY KEY,
    meeting_id UUID UNIQUE NOT NULL,
    title VARCHAR(200),
    description TEXT,
    host_user_id BIGINT REFERENCES users(id),
    max_participants INTEGER DEFAULT 100,
    start_time TIMESTAMP,
    end_time TIMESTAMP,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

**字段说明：**
- `id`: 会议内部唯一标识符，主键，自增
- `meeting_id`: 会议公开唯一标识符，UUID格式
- `title`: 会议标题
- `description`: 会议描述
- `host_user_id`: 会议主持人用户ID，外键关联users表
- `max_participants`: 最大参与人数
- `start_time`: 会议计划开始时间
- `end_time`: 会议结束时间
- `is_active`: 会议是否有效
- `created_at`: 创建时间
- `updated_at`: 更新时间

### 2.3 邀请码表 (invitations)

存储会议邀请码信息。

```sql
CREATE TABLE invitations (
    id BIGSERIAL PRIMARY KEY,
    meeting_id BIGINT REFERENCES meetings(id),
    invite_code VARCHAR(50) UNIQUE NOT NULL,
    expires_at TIMESTAMP,
    max_uses INTEGER DEFAULT 1,
    used_count INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_by BIGINT REFERENCES users(id)
);
```

**字段说明：**
- `id`: 邀请码唯一标识符，主键，自增
- `meeting_id`: 关联的会议ID，外键关联meetings表
- `invite_code`: 邀请码字符串，唯一
- `expires_at`: 过期时间
- `max_uses`: 最大使用次数
- `used_count`: 已使用次数
- `is_active`: 邀请码是否有效
- `created_at`: 创建时间
- `created_by`: 创建者用户ID，外键关联users表

### 2.4 会议参与表 (meeting_participants)

存储会议参与者信息。

```sql
CREATE TABLE meeting_participants (
    id BIGSERIAL PRIMARY KEY,
    meeting_id BIGINT REFERENCES meetings(id),
    user_id BIGINT REFERENCES users(id),
    join_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    leave_time TIMESTAMP,
    role VARCHAR(20) DEFAULT 'participant', -- participant, host, moderator
    is_active BOOLEAN DEFAULT true
);
```

**字段说明：**
- `id`: 参与记录唯一标识符，主键，自增
- `meeting_id`: 关联的会议ID，外键关联meetings表
- `user_id`: 参与用户ID，外键关联users表
- `join_time`: 加入时间
- `leave_time`: 离开时间
- `role`: 用户角色（participant: 参与者, host: 主持人, moderator: 管理员）
- `is_active`: 是否仍在会议中

### 2.5 聊天消息表 (chat_messages)

存储会议聊天消息。

```sql
CREATE TABLE chat_messages (
    id BIGSERIAL PRIMARY KEY,
    meeting_id BIGINT REFERENCES meetings(id),
    sender_user_id BIGINT REFERENCES users(id),
    message_type VARCHAR(20) DEFAULT 'text', -- text, image, file
    content TEXT,
    sent_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    is_deleted BOOLEAN DEFAULT false
);
```

**字段说明：**
- `id`: 消息唯一标识符，主键，自增
- `meeting_id`: 关联的会议ID，外键关联meetings表
- `sender_user_id`: 发送者用户ID，外键关联users表
- `message_type`: 消息类型（text: 文本, image: 图片, file: 文件）
- `content`: 消息内容
- `sent_at`: 发送时间
- `is_deleted`: 是否已删除

### 2.6 录制文件表 (recordings)

存储会议录制文件信息。

```sql
CREATE TABLE recordings (
    id BIGSERIAL PRIMARY KEY,
    meeting_id BIGINT REFERENCES meetings(id),
    file_url TEXT,
    file_size BIGINT,
    duration INTEGER, -- seconds
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_by BIGINT REFERENCES users(id),
    is_available BOOLEAN DEFAULT true
);
```

**字段说明：**
- `id`: 录制文件唯一标识符，主键，自增
- `meeting_id`: 关联的会议ID，外键关联meetings表
- `file_url`: 录制文件URL
- `file_size`: 文件大小（字节）
- `duration`: 录制时长（秒）
- `created_at`: 创建时间
- `created_by`: 创建者用户ID，外键关联users表
- `is_available`: 文件是否可用

## 3. 索引设计

为了提高查询性能，需要在关键字段上创建索引。

```sql
-- 用户相关索引
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_username ON users(username);

-- 会议相关索引
CREATE INDEX idx_meetings_meeting_id ON meetings(meeting_id);
CREATE INDEX idx_meetings_host_user_id ON meetings(host_user_id);
CREATE INDEX idx_meetings_created_at ON meetings(created_at);

-- 邀请码相关索引
CREATE INDEX idx_invitations_invite_code ON invitations(invite_code);
CREATE INDEX idx_invitations_meeting_id ON invitations(meeting_id);

-- 会议参与相关索引
CREATE INDEX idx_meeting_participants_meeting_id ON meeting_participants(meeting_id);
CREATE INDEX idx_meeting_participants_user_id ON meeting_participants(user_id);
CREATE INDEX idx_meeting_participants_join_time ON meeting_participants(join_time);

-- 聊天消息相关索引
CREATE INDEX idx_chat_messages_meeting_id ON chat_messages(meeting_id);
CREATE INDEX idx_chat_messages_sent_at ON chat_messages(sent_at);
```

## 4. 数据库约束

### 4.1 外键约束
- `meetings.host_user_id` 引用 `users.id`
- `invitations.meeting_id` 引用 `meetings.id`
- `invitations.created_by` 引用 `users.id`
- `meeting_participants.meeting_id` 引用 `meetings.id`
- `meeting_participants.user_id` 引用 `users.id`
- `chat_messages.meeting_id` 引用 `meetings.id`
- `chat_messages.sender_user_id` 引用 `users.id`
- `recordings.meeting_id` 引用 `meetings.id`
- `recordings.created_by` 引用 `users.id`

### 4.2 唯一性约束
- `users.username` 唯一
- `users.email` 唯一
- `meetings.meeting_id` 唯一
- `invitations.invite_code` 唯一

## 5. 数据库初始化脚本

```sql
-- 创建数据库
CREATE DATABASE meeting_app;

-- 连接到数据库
\c meeting_app;

-- 创建表
-- (此处省略上面已定义的CREATE TABLE语句)

-- 创建索引
-- (此处省略上面已定义的CREATE INDEX语句)

-- 插入初始数据（如果有）
-- INSERT INTO users (...) VALUES (...);
```

## 6. 数据库备份与恢复策略

### 6.1 备份策略
- 每日全量备份
- 每小时增量备份
- 备份文件加密存储
- 异地备份存储

### 6.2 恢复策略
- 定期测试备份文件的完整性
- 制定详细的灾难恢复计划
- 建立备份恢复演练机制

## 7. 性能优化建议

1. 定期分析和更新表统计信息
2. 对大表进行分区处理
3. 合理设置数据库缓存参数
4. 监控慢查询并进行优化
5. 定期清理无用的历史数据