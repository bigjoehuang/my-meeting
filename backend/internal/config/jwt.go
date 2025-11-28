package config

// JWTConfig holds JWT configuration
type JWTConfig struct {
	Secret string
	Expire int // Expiration time in seconds
}

// LoadJWTConfig loads JWT configuration
func LoadJWTConfig() *JWTConfig {
	// In a real application, you would load these from environment variables or a config file
	// For now, using default values from config.yaml
	return &JWTConfig{
		Secret: "meeting_app_secret_key",
		Expire: 86400, // 24 hours
	}
}

