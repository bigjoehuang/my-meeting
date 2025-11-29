package config

// LoadJWTConfig loads JWT configuration from unified config
func LoadJWTConfig() *JWTConfig {
	cfg := GetConfig()
	return &cfg.JWT
}

