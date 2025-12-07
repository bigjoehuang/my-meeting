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
	Meeting  MeetingConfig  `mapstructure:"meeting"`
}

// ServerConfig holds server configuration
type ServerConfig struct {
	Port string `mapstructure:"port"`
	Mode string `mapstructure:"mode"` // debug, release
}

// DatabaseConfig holds database configuration
type DatabaseConfig struct {
	Type        string `mapstructure:"type"`         // "mysql" (only MySQL is supported)
	Host        string `mapstructure:"host"`
	Port        int    `mapstructure:"port"`
	User        string `mapstructure:"user"`
	Password    string `mapstructure:"password"`
	DBName      string `mapstructure:"dbname"`
	EnableSQLLog bool  `mapstructure:"enable_sql_log"` // 是否启用SQL日志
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
	STUNServers []string          `mapstructure:"stun_servers"`
	TURNServers []string          `mapstructure:"turn_servers"`
	Media       MediaQualityConfig `mapstructure:"media"`
	ICE         ICEConfig          `mapstructure:"ice"`
}

// MediaQualityConfig holds media quality configuration
type MediaQualityConfig struct {
	Audio AudioConfig `mapstructure:"audio"`
}

// AudioConfig holds audio quality configuration
type AudioConfig struct {
	// Codec preferences (ordered by priority, e.g., ["opus", "pcmu", "pcma"])
	CodecPriority []string `mapstructure:"codec_priority"`
	// Sample rate in Hz (e.g., 48000, 16000)
	SampleRate int `mapstructure:"sample_rate"`
	// Bitrate in bps (e.g., 64000, 32000)
	Bitrate int `mapstructure:"bitrate"`
	// Enable echo cancellation
	EchoCancellation bool `mapstructure:"echo_cancellation"`
	// Enable noise suppression
	NoiseSuppression bool `mapstructure:"noise_suppression"`
	// Enable automatic gain control
	AutoGainControl bool `mapstructure:"auto_gain_control"`
	// Number of audio channels (1 for mono, 2 for stereo)
	Channels int `mapstructure:"channels"`
}

// ICEConfig holds ICE connection configuration
type ICEConfig struct {
	// ICE candidate policy: "all", "relay", "none"
	ICECandidatePolicy string `mapstructure:"ice_candidate_policy"`
	// ICE connection receiving timeout in seconds
	ICEReceivingTimeout int `mapstructure:"ice_receiving_timeout"`
	// ICE restart timeout in seconds
	ICERestartTimeout int `mapstructure:"ice_restart_timeout"`
	// Enable ICE connection state monitoring
	EnableMonitoring bool `mapstructure:"enable_monitoring"`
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

// MeetingConfig holds meeting configuration
type MeetingConfig struct {
	MaxParticipants int `mapstructure:"max_participants"` // Default maximum participants per meeting
}

var globalConfig *Config

// LoadConfig loads configuration from file and environment variables
// Supports multi-environment configuration:
// 1. Load base config.yaml
// 2. Load environment-specific config (config.{env}.yaml) if exists
// 3. Override with environment variables
// Environment is determined by MEETING_ENV or APP_ENV environment variable
func LoadConfig(configPath string) (*Config, error) {
	// Get environment (default to "dev")
	env := getEnvironment()
	
	// Set default config path if not provided
	configDir := ""
	if configPath == "" {
		// Try to find config directory relative to project root
		workDir, _ := os.Getwd()
		configDir = filepath.Join(workDir, "..", "config", "backend")
		
		// If not found, try absolute path
		if _, err := os.Stat(configDir); os.IsNotExist(err) {
			configDir = filepath.Join(workDir, "config", "backend")
		}
	} else {
		configDir = filepath.Dir(configPath)
	}

	viper.SetConfigType("yaml")

	// Enable environment variable override
	viper.AutomaticEnv()
	viper.SetEnvPrefix("MEETING")
	
	// Set defaults first
	setDefaults()

	// Step 1: Load base config.yaml
	baseConfigPath := filepath.Join(configDir, "config.yaml")
	if configPath != "" {
		baseConfigPath = configPath
	}
	
	viper.SetConfigFile(baseConfigPath)
	if err := viper.ReadInConfig(); err != nil {
		// Base config is optional if environment config exists
		if env == "dev" {
			return nil, fmt.Errorf("failed to read base config file: %w", err)
		}
	} else {
		// Merge base config
		if err := viper.MergeInConfig(); err != nil {
			return nil, fmt.Errorf("failed to merge base config: %w", err)
		}
	}

	// Step 2: Load environment-specific config if exists
	envConfigPath := filepath.Join(configDir, fmt.Sprintf("config.%s.yaml", env))
	if _, err := os.Stat(envConfigPath); err == nil {
		viper.SetConfigFile(envConfigPath)
		if err := viper.MergeInConfig(); err != nil {
			return nil, fmt.Errorf("failed to merge environment config (%s): %w", envConfigPath, err)
		}
	}

	// Unmarshal config
	var config Config
	if err := viper.Unmarshal(&config); err != nil {
		return nil, fmt.Errorf("failed to unmarshal config: %w", err)
	}

	// Step 3: Override with environment variables if set
	overrideWithEnv(&config)

	globalConfig = &config
	return &config, nil
}

// getEnvironment returns the current environment
// Checks MEETING_ENV first, then APP_ENV, defaults to "dev"
func getEnvironment() string {
	if env := os.Getenv("MEETING_ENV"); env != "" {
		return env
	}
	if env := os.Getenv("APP_ENV"); env != "" {
		return env
	}
	return "dev" // Default to development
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
	viper.SetDefault("database.type", "mysql") // Only MySQL is supported
	viper.SetDefault("database.host", "localhost")
	viper.SetDefault("database.port", 3306) // MySQL default port
	viper.SetDefault("database.user", "root")
	viper.SetDefault("database.password", "root@local")
	viper.SetDefault("database.dbname", "meeting")
	viper.SetDefault("database.enable_sql_log", false) // 默认关闭SQL日志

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
	
	// WebRTC Media Quality defaults
	viper.SetDefault("webrtc.media.audio.codec_priority", []string{"opus", "pcmu", "pcma"})
	viper.SetDefault("webrtc.media.audio.sample_rate", 48000)
	viper.SetDefault("webrtc.media.audio.bitrate", 64000)
	viper.SetDefault("webrtc.media.audio.echo_cancellation", true)
	viper.SetDefault("webrtc.media.audio.noise_suppression", true)
	viper.SetDefault("webrtc.media.audio.auto_gain_control", true)
	viper.SetDefault("webrtc.media.audio.channels", 1)
	
	// WebRTC ICE defaults
	viper.SetDefault("webrtc.ice.ice_candidate_policy", "all")
	viper.SetDefault("webrtc.ice.ice_receiving_timeout", 30)
	viper.SetDefault("webrtc.ice.ice_restart_timeout", 10)
	viper.SetDefault("webrtc.ice.enable_monitoring", true)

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

	// Meeting defaults
	viper.SetDefault("meeting.max_participants", 100)
}

// overrideWithEnv overrides config with environment variables
// Environment variables take highest priority and override all config file values
func overrideWithEnv(config *Config) {
	// Server config
	if port := os.Getenv("MEETING_SERVER_PORT"); port != "" {
		config.Server.Port = port
	}
	if mode := os.Getenv("MEETING_SERVER_MODE"); mode != "" {
		config.Server.Mode = mode
	}

	// Database config
	if host := os.Getenv("MEETING_DATABASE_HOST"); host != "" {
		config.Database.Host = host
	}
	if portStr := os.Getenv("MEETING_DATABASE_PORT"); portStr != "" {
		if port, err := parseInt(portStr); err == nil {
			config.Database.Port = port
		}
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
	if enableSQLLogStr := os.Getenv("MEETING_DATABASE_ENABLE_SQL_LOG"); enableSQLLogStr != "" {
		if enableSQLLog, err := parseBool(enableSQLLogStr); err == nil {
			config.Database.EnableSQLLog = enableSQLLog
		}
	}
	// SSLMode已移除，仅支持MySQL

	// Redis config
	if addr := os.Getenv("MEETING_REDIS_ADDR"); addr != "" {
		config.Redis.Addr = addr
	}
	if password := os.Getenv("MEETING_REDIS_PASSWORD"); password != "" {
		config.Redis.Password = password
	}
	if dbStr := os.Getenv("MEETING_REDIS_DB"); dbStr != "" {
		if db, err := parseInt(dbStr); err == nil {
			config.Redis.DB = db
		}
	}

	// JWT config
	if secret := os.Getenv("MEETING_JWT_SECRET"); secret != "" {
		config.JWT.Secret = secret
	}
	if expireStr := os.Getenv("MEETING_JWT_EXPIRE"); expireStr != "" {
		if expire, err := parseInt(expireStr); err == nil {
			config.JWT.Expire = expire
		}
	}

	// Log config
	if level := os.Getenv("MEETING_LOG_LEVEL"); level != "" {
		config.Log.Level = level
	}
	if format := os.Getenv("MEETING_LOG_FORMAT"); format != "" {
		config.Log.Format = format
	}

	// Recording config
	if storagePath := os.Getenv("MEETING_RECORDING_STORAGE_PATH"); storagePath != "" {
		config.Recording.StoragePath = storagePath
	}

	// Meeting config
	if maxParticipantsStr := os.Getenv("MEETING_MAX_PARTICIPANTS"); maxParticipantsStr != "" {
		if maxParticipants, err := parseInt(maxParticipantsStr); err == nil {
			config.Meeting.MaxParticipants = maxParticipants
		}
	}
}

// parseInt parses a string to int, returns error if parsing fails
func parseInt(s string) (int, error) {
	var result int
	_, err := fmt.Sscanf(s, "%d", &result)
	return result, err
}

// parseBool parses a string to bool, returns error if parsing fails
func parseBool(s string) (bool, error) {
	switch s {
	case "true", "1", "yes", "on":
		return true, nil
	case "false", "0", "no", "off":
		return false, nil
	default:
		return false, fmt.Errorf("invalid bool value: %s", s)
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
			Type:        "mysql", // Only MySQL is supported
			Host:        "localhost",
			Port:        3306, // MySQL default port
			User:        "root",
			Password:    "root@local",
			DBName:      "meeting",
			EnableSQLLog: false, // 默认关闭SQL日志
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
			Media: MediaQualityConfig{
				Audio: AudioConfig{
					CodecPriority:    []string{"opus", "pcmu", "pcma"},
					SampleRate:       48000,
					Bitrate:          64000,
					EchoCancellation: true,
					NoiseSuppression: true,
					AutoGainControl:  true,
					Channels:         1,
				},
			},
			ICE: ICEConfig{
				ICECandidatePolicy:  "all",
				ICEReceivingTimeout: 30,
				ICERestartTimeout:    10,
				EnableMonitoring:     true,
			},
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
		Meeting: MeetingConfig{
			MaxParticipants: 100,
		},
	}
}

