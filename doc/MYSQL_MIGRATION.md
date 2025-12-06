# MySQL迁移指南

## 概述

系统现在支持两种数据库：
- **PostgreSQL** (默认)
- **MySQL 8**

可以在配置文件中切换数据库类型，无需修改代码。

## 配置MySQL

### 1. 更新配置文件

编辑 `config/backend/config.dev.yaml` (或其他环境配置文件)：

```yaml
database:
  type: mysql  # 切换到MySQL
  host: localhost
  port: 3306
  user: root
  password: root@local
  dbname: meeting
  # MySQL不使用sslmode选项
```

### 2. 创建MySQL数据库

```bash
mysql -u root -p
CREATE DATABASE meeting CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
EXIT;
```

### 3. 执行Schema创建脚本

```bash
mysql -u root -p meeting < backend/internal/repository/schema_mysql.sql
```

### 4. 验证连接

启动服务器，检查日志确认连接成功：
```bash
cd backend
./bin/server
```

应该看到类似日志：
```
INFO Successfully connected to database  type=mysql host=localhost port=3306 database=meeting
```

## 切换回PostgreSQL

### 1. 更新配置文件

```yaml
database:
  type: postgres  # 切换回PostgreSQL
  host: localhost
  port: 5432
  user: meeting_user
  password: meeting_pass
  dbname: meeting_app_dev
  sslmode: disable
```

### 2. 重启服务器

PostgreSQL的schema应该已经存在，直接重启即可。

## 技术实现

### SQL适配器

系统使用 `SQLAdapter` 处理不同数据库的SQL语法差异：

1. **占位符转换**:
   - PostgreSQL: `$1, $2, $3...`
   - MySQL: `?, ?, ?...`

2. **自增ID获取**:
   - PostgreSQL: `RETURNING id`
   - MySQL: `LAST_INSERT_ID()`

3. **UUID处理**:
   - PostgreSQL: 原生UUID类型
   - MySQL: CHAR(36)字符串存储

### Repository层

所有repository都使用 `SQLAdapter` 自动处理SQL差异，无需手动修改SQL语句。

## 注意事项

1. **数据迁移**: 如果需要迁移现有数据，需要编写数据迁移脚本
2. **UUID格式**: MySQL使用CHAR(36)存储UUID字符串，代码会自动处理转换
3. **时区**: MySQL连接字符串包含 `parseTime=true&loc=Local` 确保时间解析正确
4. **字符集**: MySQL使用 `utf8mb4` 字符集支持完整的UTF-8字符

## 测试

### 测试MySQL连接

```bash
cd backend/scripts
python3 test_api_refactored.py
```

### 验证功能

1. 用户注册/登录
2. 创建会议
3. 加入会议
4. 发送消息
5. 转交主持人

所有功能应该与PostgreSQL版本完全一致。





