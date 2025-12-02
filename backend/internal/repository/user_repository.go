package repository

import (
	"database/sql"
	"time"

	"meeting-app/internal/model"
)

// UserRepository defines the interface for user data operations
type UserRepository interface {
	Create(user *model.User) error
	GetByID(id int64) (*model.User, error)
	GetByUsername(username string) (*model.User, error)
	GetByEmail(email string) (*model.User, error)
	Update(user *model.User) error
	Delete(id int64) error
	UpdateLastLogin(id int64) error
}

// userRepository implements UserRepository interface
type userRepository struct {
	db      *sql.DB
	adapter *SQLAdapter
}

// NewUserRepository creates a new instance of UserRepository
func NewUserRepository(db *sql.DB) UserRepository {
	return &userRepository{
		db:      db,
		adapter: NewSQLAdapter(),
	}
}

// Create inserts a new user into the database
func (r *userRepository) Create(user *model.User) error {
	now := time.Now()
	
	if r.adapter.IsMySQL() {
		query := `
			INSERT INTO users (username, email, password_hash, nickname, avatar_url, created_at, updated_at)
			VALUES (?, ?, ?, ?, ?, ?, ?)`
		
		result, err := r.db.Exec(query, user.Username, user.Email, user.PasswordHash, user.Nickname, user.AvatarURL, now, now)
		if err != nil {
			return err
		}
		
		id, err := result.LastInsertId()
		if err != nil {
			return err
		}
		user.ID = id
		user.CreatedAt = now
		user.UpdatedAt = now
		return nil
	} else {
		query := `
			INSERT INTO users (username, email, password_hash, nickname, avatar_url, created_at, updated_at)
			VALUES ($1, $2, $3, $4, $5, $6, $7)
			RETURNING id, created_at, updated_at`
		
		err := r.db.QueryRow(query, user.Username, user.Email, user.PasswordHash, user.Nickname, user.AvatarURL, now, now).
			Scan(&user.ID, &user.CreatedAt, &user.UpdatedAt)
		
		if err != nil {
			return err
		}
		
		user.CreatedAt = now
		user.UpdatedAt = now
		return nil
	}
}

// GetByID retrieves a user by ID
func (r *userRepository) GetByID(id int64) (*model.User, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, username, email, password_hash, nickname, avatar_url, created_at, updated_at, last_login_at, is_active
		FROM users
		WHERE id = $1`)

	user := &model.User{}
	err := r.db.QueryRow(query, id).
		Scan(&user.ID, &user.Username, &user.Email, &user.PasswordHash, &user.Nickname,
			&user.AvatarURL, &user.CreatedAt, &user.UpdatedAt, &user.LastLoginAt, &user.IsActive)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	return user, nil
}

// GetByUsername retrieves a user by username
func (r *userRepository) GetByUsername(username string) (*model.User, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, username, email, password_hash, nickname, avatar_url, created_at, updated_at, last_login_at, is_active
		FROM users
		WHERE username = $1`)

	user := &model.User{}
	err := r.db.QueryRow(query, username).
		Scan(&user.ID, &user.Username, &user.Email, &user.PasswordHash, &user.Nickname,
			&user.AvatarURL, &user.CreatedAt, &user.UpdatedAt, &user.LastLoginAt, &user.IsActive)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	return user, nil
}

// GetByEmail retrieves a user by email
func (r *userRepository) GetByEmail(email string) (*model.User, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, username, email, password_hash, nickname, avatar_url, created_at, updated_at, last_login_at, is_active
		FROM users
		WHERE email = $1`)

	user := &model.User{}
	err := r.db.QueryRow(query, email).
		Scan(&user.ID, &user.Username, &user.Email, &user.PasswordHash, &user.Nickname,
			&user.AvatarURL, &user.CreatedAt, &user.UpdatedAt, &user.LastLoginAt, &user.IsActive)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	return user, nil
}

// Update updates a user's information
func (r *userRepository) Update(user *model.User) error {
	query := r.adapter.ConvertPlaceholders(`
		UPDATE users
		SET username = $1, email = $2, nickname = $3, avatar_url = $4, updated_at = $5
		WHERE id = $6`)

	now := time.Now()
	result, err := r.db.Exec(query, user.Username, user.Email, user.Nickname, user.AvatarURL, now, user.ID)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	user.UpdatedAt = now
	return nil
}

// Delete removes a user from the database
func (r *userRepository) Delete(id int64) error {
	query := r.adapter.ConvertPlaceholders(`DELETE FROM users WHERE id = $1`)

	result, err := r.db.Exec(query, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// UpdateLastLogin updates the last login time for a user
func (r *userRepository) UpdateLastLogin(id int64) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE users SET last_login_at = $1 WHERE id = $2`)

	now := time.Now()
	result, err := r.db.Exec(query, now, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}
