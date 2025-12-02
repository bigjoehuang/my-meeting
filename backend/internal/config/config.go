package config

import (
	"fmt"
	"os"
	"path/filepath"

	"github.com/spf13/viper"
)

// Config holds all application configuration
type Config struct {
	Server   ServerConfig   `mapstructure:"server"`
	Database DatabaseConfig `mapstructure:"database"`
	Redis    RedisConfig    `mapstructure:"redis"`
	JWT      JWTConfig      `mapstructure:"jwt"`
	WebRTC   WebRTCConfig   `mapstructure:"webrtc"`
	CORS     CORSConfig     `mapstructure:"cors"`
	Log      LogConfig      `mapstructure:"log"`
	Recording RecordingConfig `mapstructure:"recording"`
}

// ServerConfig holds server configuration
type ServerConfig struct {
	Port string `mapstructure:"port"`
	Mode string `mapstructure:"mode"` // debug, release
}

// DatabaseConfig holds database configuration
type DatabaseConfig struct {
	Host     string `mapstructure:"host"`
	Port     int    `mapstructure:"port"`
	User     string `mapstructure:"user"`
	Password string `mapstructure:"password"`
	DBName   string `mapstructure:"dbname"`
	SSLMode  string `mapstructure:"sslmode"`
}

// RedisConfig holds Redis configuration
type RedisConfig struct {
	Addr     string `mapstructure:"addr"`
	Password string `mapstructure:"password"`
	DB       int    `mapstructure:"db"`
}

// JWTConfig holds JWT configuration
type JWTConfig struct {
	Secret string `mapstructure:"secret"`
	Expire int    `mapstructure:"expire"` // Expiration time in seconds
}

// WebRTCConfig holds WebRTC configuration
type WebRTCConfig struct {
	STUNServers []string `mapstructure:"stun_servers"`
	TURNServers []string `mapstructure:"turn_servers"`
}

// CORSConfig holds CORS configuration
type CORSConfig struct {
	AllowedOrigins  []string `mapstructure:"allowed_origins"`
	AllowCredentials bool    `mapstructure:"allow_credentials"`
	MaxAge          int      `mapstructure:"max_age"`
}

// LogConfig holds logging configuration
type LogConfig struct {
	Level  string `mapstructure:"level"`  // debug, info, warn, error
	Format string `mapstructure:"format"` // json, text
}

// RecordingConfig holds recording configuration
type RecordingConfig struct {
	StoragePath string `mapstructure:"storage_path"` // Path to store recording files
}

var globalConfig *Config

// LoadConfig loads configuration from file and environment variables
func LoadConfig(configPath string) (*Config, error) {
	// Set default config path if not provided
	if configPath == "" {
		// Try to find config file relative to project root
		workDir, _ := os.Getwd()
		configPath = filepath.Join(workDir, "..", "config", "backend", "config.yaml")
		
		// If not found, try absolute path
		if _, err := os.Stat(configPath); os.IsNotExist(err) {
			configPath = filepath.Join(workDir, "config", "backend", "config.yaml")
		}
	}

	viper.SetConfigFile(configPath)
	viper.SetConfigType("yaml")

	// Enable environment variable override
	viper.AutomaticEnv()
	viper.SetEnvPrefix("MEETING")

	// Set defaults
	setDefaults()

	// Read config file
	if err := viper.ReadInConfig(); err != nil {
		return nil, fmt.Errorf("failed to read config file: %w", err)
	}

	var config Config
	if err := viper.Unmarshal(&config); err != nil {
		return nil, fmt.Errorf("failed to unmarshal config: %w", err)
	}

	// Override with environment variables if set
	overrideWithEnv(&config)

	globalConfig = &config
	return &config, nil
}

// GetConfig returns the global configuration
func GetConfig() *Config {
	if globalConfig == nil {
		// Try to load with default path
		config, err := LoadConfig("")
		if err != nil {
			// Fallback to defaults
			globalConfig = getDefaultConfig()
		} else {
			globalConfig = config
		}
	}
	return globalConfig
}

// setDefaults sets default configuration values
func setDefaults() {
	// Server defaults
	viper.SetDefault("server.port", "8080")
	viper.SetDefault("server.mode", "debug")

	// Database defaults
	viper.SetDefault("database.host", "localhost")
	viper.SetDefault("database.port", 5432)
	viper.SetDefault("database.user", "meeting_user")
	viper.SetDefault("database.password", "meeting_pass")
	viper.SetDefault("database.dbname", "meeting_app")
	viper.SetDefault("database.sslmode", "disable")

	// Redis defaults
	viper.SetDefault("redis.addr", "localhost:6379")
	viper.SetDefault("redis.password", "")
	viper.SetDefault("redis.db", 0)

	// JWT defaults
	viper.SetDefault("jwt.secret", "meeting_app_secret_key")
	viper.SetDefault("jwt.expire", 86400)

	// WebRTC defaults
	viper.SetDefault("webrtc.stun_servers", []string{"stun:stun.l.google.com:19302"})
	viper.SetDefault("webrtc.turn_servers", []string{})

	// CORS defaults
	viper.SetDefault("cors.allowed_origins", []string{
		"http://localhost:3000",
		"http://localhost:8080",
		"http://127.0.0.1:3000",
		"http://127.0.0.1:8080",
	})
	viper.SetDefault("cors.allow_credentials", true)
	viper.SetDefault("cors.max_age", 86400)

	// Log defaults
	viper.SetDefault("log.level", "info")
	viper.SetDefault("log.format", "text") // text for development, json for production

	// Recording defaults
	viper.SetDefault("recording.storage_path", "./recordings")
}

// overrideWithEnv overrides config with environment variables
func overrideWithEnv(config *Config) {
	if port := os.Getenv("MEETING_SERVER_PORT"); port != "" {
		config.Server.Port = port
	}
	if mode := os.Getenv("MEETING_SERVER_MODE"); mode != "" {
		config.Server.Mode = mode
	}

	if host := os.Getenv("MEETING_DATABASE_HOST"); host != "" {
		config.Database.Host = host
	}
	if user := os.Getenv("MEETING_DATABASE_USER"); user != "" {
		config.Database.User = user
	}
	if password := os.Getenv("MEETING_DATABASE_PASSWORD"); password != "" {
		config.Database.Password = password
	}
	if dbname := os.Getenv("MEETING_DATABASE_DBNAME"); dbname != "" {
		config.Database.DBName = dbname
	}

	if secret := os.Getenv("MEETING_JWT_SECRET"); secret != "" {
		config.JWT.Secret = secret
	}
}

// getDefaultConfig returns default configuration
func getDefaultConfig() *Config {
	return &Config{
		Server: ServerConfig{
			Port: "8080",
			Mode: "debug",
		},
		Database: DatabaseConfig{
			Host:     "localhost",
			Port:     5432,
			User:     "meeting_user",
			Password: "meeting_pass",
			DBName:   "meeting_app",
			SSLMode:  "disable",
		},
		Redis: RedisConfig{
			Addr:     "localhost:6379",
			Password: "",
			DB:       0,
		},
		JWT: JWTConfig{
			Secret: "meeting_app_secret_key",
			Expire: 86400,
		},
		WebRTC: WebRTCConfig{
			STUNServers: []string{"stun:stun.l.google.com:19302"},
			TURNServers: []string{},
		},
		CORS: CORSConfig{
			AllowedOrigins: []string{
				"http://localhost:3000",
				"http://localhost:8080",
				"http://127.0.0.1:3000",
				"http://127.0.0.1:8080",
			},
			AllowCredentials: true,
			MaxAge:           86400,
		},
		Log: LogConfig{
			Level:  "info",
			Format: "text",
		},
		Recording: RecordingConfig{
			StoragePath: "./recordings",
		},
	}
}

