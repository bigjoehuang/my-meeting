package logger

import (
	"context"
	"errors"
	"time"

	"gorm.io/gorm/logger"
)

// GormLogger 是 GORM 日志适配器
// 使用统一的 logrus logger，确保与 GIN 日志格式一致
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
		Logger.WithFields(map[string]interface{}{
			"component": "gorm",
			"data":      data,
		}).Info(msg)
	}
}

// Warn 打印警告
func (l *GormLogger) Warn(ctx context.Context, msg string, data ...interface{}) {
	if l.level >= logger.Warn {
		Logger.WithFields(map[string]interface{}{
			"component": "gorm",
			"data":      data,
		}).Warn(msg)
	}
}

// Error 打印错误
func (l *GormLogger) Error(ctx context.Context, msg string, data ...interface{}) {
	if l.level >= logger.Error {
		Logger.WithFields(map[string]interface{}{
			"component": "gorm",
			"data":      data,
		}).Error(msg)
	}
}

// Trace 打印 SQL 查询
func (l *GormLogger) Trace(ctx context.Context, begin time.Time, fc func() (string, int64), err error) {
	if l.level == logger.Silent {
		return
	}

	elapsed := time.Since(begin)
	sql, rows := fc()
	latencyMs := float64(elapsed.Nanoseconds()) / 1e6

	// 构建统一的日志字段
	fields := map[string]interface{}{
		"component": "gorm",
		"sql":       sql,
		"rows":      rows,
		"latency_ms": latencyMs,
		"latency":   elapsed.String(),
	}

	switch {
	case err != nil && l.level >= logger.Error && (!errors.Is(err, logger.ErrRecordNotFound)):
		// 错误情况：显示错误信息
		fields["error"] = err.Error()
		Logger.WithFields(fields).Error("SQL Query Error")
	case elapsed > 200*time.Millisecond && l.level >= logger.Warn:
		// 慢查询：超过 200ms 的查询显示为警告
		Logger.WithFields(fields).Warn("Slow SQL Query")
	case l.level == logger.Info:
		// Info 级别显示所有 SQL 查询
		Logger.WithFields(fields).Info("SQL Query")
	}
}

