package logger

import (
	"context"
	"errors"
	"fmt"
	"time"

	"gorm.io/gorm/logger"
)

// GormLogger 是 GORM 日志适配器
// 使用标准输出直接打印 SQL，避免循环依赖
type GormLogger struct {
	level logger.LogLevel
}

// NewGormLogger 创建新的 GORM logger
func NewGormLogger(level logger.LogLevel) logger.Interface {
	return &GormLogger{
		level: level,
	}
}

// LogMode 设置日志级别
func (l *GormLogger) LogMode(level logger.LogLevel) logger.Interface {
	newLogger := *l
	newLogger.level = level
	return &newLogger
}

// Info 打印信息
func (l *GormLogger) Info(ctx context.Context, msg string, data ...interface{}) {
	if l.level >= logger.Info {
		fmt.Printf("[GORM] [Info] %s %v\n", msg, data)
	}
}

// Warn 打印警告
func (l *GormLogger) Warn(ctx context.Context, msg string, data ...interface{}) {
	if l.level >= logger.Warn {
		fmt.Printf("[GORM] [Warn] %s %v\n", msg, data)
	}
}

// Error 打印错误
func (l *GormLogger) Error(ctx context.Context, msg string, data ...interface{}) {
	if l.level >= logger.Error {
		fmt.Printf("[GORM] [Error] %s %v\n", msg, data)
	}
}

// Trace 打印 SQL 查询
func (l *GormLogger) Trace(ctx context.Context, begin time.Time, fc func() (string, int64), err error) {
	if l.level == logger.Silent {
		return
	}

	elapsed := time.Since(begin)
	sql, rows := fc()

	switch {
	case err != nil && l.level >= logger.Error && (!errors.Is(err, logger.ErrRecordNotFound)):
		// 错误情况：显示错误信息
		fmt.Printf("[GORM] [Error] [%.3fms] [rows:%v] %s | %v\n", float64(elapsed.Nanoseconds())/1e6, rows, sql, err)
	case elapsed > 200*time.Millisecond && l.level >= logger.Warn:
		// 慢查询：超过 200ms 的查询显示为警告
		fmt.Printf("[GORM] [Warn] [%.3fms] [rows:%v] %s\n", float64(elapsed.Nanoseconds())/1e6, rows, sql)
	case l.level == logger.Info:
		// Info 级别显示所有 SQL 查询
		fmt.Printf("[GORM] [SQL] [%.3fms] [rows:%v] %s\n", float64(elapsed.Nanoseconds())/1e6, rows, sql)
	}
}

