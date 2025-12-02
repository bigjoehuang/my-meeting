# 配置文件说明

## 配置文件结构

配置文件采用分层结构：
- `config.yaml`: 基础配置文件，包含所有环境的通用配置
- `config.dev.yaml`: 开发环境配置，覆盖基础配置
- `config.staging.yaml`: 预发布环境配置，覆盖基础配置
- `config.prod.yaml`: 生产环境配置，覆盖基础配置

## 环境变量

通过 `MEETING_ENV` 或 `APP_ENV` 环境变量指定使用哪个环境的配置：
```bash
export MEETING_ENV=dev    # 使用开发环境配置
export MEETING_ENV=staging # 使用预发布环境配置
export MEETING_ENV=prod   # 使用生产环境配置
```

## 数据库配置

### 支持的数据库类型

系统支持两种数据库：
- **PostgreSQL**: 默认数据库
- **MySQL 8**: 可选数据库

### 数据库类型配置

在配置文件中通过 `database.type` 字段指定数据库类型：

```yaml
database:
  type: postgres  # 或 mysql
```

### PostgreSQL 配置示例

```yaml
database:
  type: postgres
  host: localhost
  port: 5432
  user: meeting_user
  password: meeting_pass
  dbname: meeting_app
  sslmode: disable  # disable, require, verify-full
```

### MySQL 配置示例

```yaml
database:
  type: mysql
  host: localhost
  port: 3306
  user: root
  password: root@local
  dbname: meeting
  # MySQL不使用sslmode选项
```

### 切换数据库

1. **切换到MySQL**:
   - 修改配置文件中的 `database.type` 为 `mysql`
   - 更新数据库连接信息（host, port, user, password, dbname）
   - 执行MySQL schema创建脚本：`mysql -u root -p meeting < backend/internal/repository/schema_mysql.sql`

2. **切换回PostgreSQL**:
   - 修改配置文件中的 `database.type` 为 `postgres`
   - 更新数据库连接信息
   - 确保PostgreSQL数据库和表已创建

### 环境变量覆盖

所有数据库配置都可以通过环境变量覆盖：

```bash
export MEETING_DATABASE_TYPE=mysql
export MEETING_DATABASE_HOST=localhost
export MEETING_DATABASE_PORT=3306
export MEETING_DATABASE_USER=root
export MEETING_DATABASE_PASSWORD=root@local
export MEETING_DATABASE_DBNAME=meeting
```

## 注意事项

1. **生产环境**: 所有敏感信息（密码、密钥等）必须通过环境变量设置，不要硬编码在配置文件中
2. **数据库迁移**: 切换数据库类型时，需要重新创建数据库schema
3. **数据迁移**: 如果需要迁移现有数据，需要编写数据迁移脚本
4. **SSL配置**: PostgreSQL使用 `sslmode` 选项，MySQL不使用此选项
