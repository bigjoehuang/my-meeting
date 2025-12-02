package repository

import (
	"meeting-app/internal/config"
	"strings"
)

// SQLAdapter 处理不同数据库的SQL语法差异
type SQLAdapter struct {
	dbType string
}

// NewSQLAdapter 创建SQL适配器
func NewSQLAdapter() *SQLAdapter {
	cfg := config.GetConfig()
	dbType := cfg.Database.Type
	if dbType == "" {
		dbType = "postgres"
	}
	return &SQLAdapter{dbType: dbType}
}

// ConvertPlaceholders 转换SQL占位符
// PostgreSQL使用 $1, $2, $3...
// MySQL使用 ?, ?, ?...
func (a *SQLAdapter) ConvertPlaceholders(query string) string {
	if a.dbType == "mysql" {
		// 将PostgreSQL的占位符 $1, $2, $3... 转换为 MySQL的 ?
		// 使用简单的替换，因为我们的查询都是顺序的
		parts := strings.Split(query, "$")
		if len(parts) == 1 {
			return query // 没有占位符，直接返回
		}
		
		result := parts[0]
		for i := 1; i < len(parts); i++ {
			// 检查是否是数字占位符
			if len(parts[i]) > 0 && parts[i][0] >= '0' && parts[i][0] <= '9' {
				// 找到数字结束位置
				j := 1
				for j < len(parts[i]) && parts[i][j] >= '0' && parts[i][j] <= '9' {
					j++
				}
				result += "?" + parts[i][j:]
			} else {
				result += "$" + parts[i]
			}
		}
		return result
	}
	// PostgreSQL，不需要转换
	return query
}

// GetLastInsertIDQuery 获取最后插入ID的查询语句
// PostgreSQL: RETURNING id
// MySQL: 使用 LAST_INSERT_ID() 函数
func (a *SQLAdapter) GetLastInsertIDQuery(columnName string) string {
	if a.dbType == "mysql" {
		return "" // MySQL使用 LAST_INSERT_ID()，不需要在查询中返回
	}
	return "RETURNING " + columnName
}

// IsMySQL 判断是否是MySQL数据库
func (a *SQLAdapter) IsMySQL() bool {
	return a.dbType == "mysql"
}

// IsPostgreSQL 判断是否是PostgreSQL数据库
func (a *SQLAdapter) IsPostgreSQL() bool {
	return a.dbType == "postgres" || a.dbType == "postgresql"
}

