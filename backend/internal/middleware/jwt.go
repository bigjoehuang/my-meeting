package middleware

import (
	"time"

	"github.com/golang-jwt/jwt/v5"

	"meeting-app/internal/config"
)

// GenerateToken generates a JWT token for a user
func GenerateToken(userID int64, username string) (string, error) {
	if jwtConfig == nil {
		jwtConfig = config.LoadJWTConfig()
	}

	expirationTime := time.Now().Add(time.Duration(jwtConfig.Expire) * time.Second)

	claims := &Claims{
		UserID:   userID,
		Username: username,
		RegisteredClaims: jwt.RegisteredClaims{
			ExpiresAt: jwt.NewNumericDate(expirationTime),
			IssuedAt:  jwt.NewNumericDate(time.Now()),
		},
	}

	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	tokenString, err := token.SignedString([]byte(jwtConfig.Secret))
	if err != nil {
		return "", err
	}

	return tokenString, nil
}

// ValidateToken validates a JWT token and returns the claims
func ValidateToken(tokenString string) (*Claims, error) {
	if jwtConfig == nil {
		jwtConfig = config.LoadJWTConfig()
	}

	claims := &Claims{}
	token, err := jwt.ParseWithClaims(tokenString, claims, func(token *jwt.Token) (interface{}, error) {
		if _, ok := token.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, jwt.ErrSignatureInvalid
		}
		return []byte(jwtConfig.Secret), nil
	})

	if err != nil {
		return nil, err
	}

	if !token.Valid {
		return nil, jwt.ErrSignatureInvalid
	}

	return claims, nil
}

// GetClaimsFromToken is an alias for ValidateToken for better readability
func GetClaimsFromToken(tokenString string) (*Claims, error) {
	return ValidateToken(tokenString)
}

