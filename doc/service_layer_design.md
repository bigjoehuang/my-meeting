# Service Layer Design

## Overview

The Service Layer is the business logic tier that sits between the HTTP handlers and the data access layer. It contains all the core business rules and logic for the application.

## Architecture

```
HTTP Handler Layer
       ↓
Service Layer (Business Logic)
       ↓
Repository Layer (Data Access)
       ↓
Database Layer
```

## Services

### 1. UserService

**Interface:**
```go
type UserService interface {
    RegisterUser(username, email, password, nickname string) (*model.User, error)
    LoginUser(username, password string) (*model.User, error)
    GetUserByID(id int64) (*model.User, error)
    GetUserByUsername(username string) (*model.User, error)
    UpdateUserProfile(id int64, nickname, avatarURL string) (*model.User, error)
    DeleteUser(id int64) error
    UpdateLastLogin(id int64) error
}
```

**Features:**
- User registration with email and username validation
- User authentication with password hashing
- User profile management
- User account deletion
- Last login tracking

**Implementation:** `internal/service/user_service.go`

### 2. MeetingService

**Interface:**
```go
type MeetingService interface {
    CreateMeeting(title, description string, hostUserID int64, maxParticipants int, startTime time.Time) (*model.Meeting, error)
    GetMeetingByID(id int64) (*model.Meeting, error)
    UpdateMeeting(id int64, title, description string) (*model.Meeting, error)
    EndMeeting(id int64) error
    DeleteMeeting(id int64) error
    
    CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error)
    GetInvitationByCode(code string) (*model.Invitation, error)
    ValidateInvitation(code string) (*model.Invitation, error)
    RevokeInvitation(code string) error
    
    JoinMeeting(meetingID int64, userID int64, role string) (*model.MeetingParticipant, error)
    LeaveMeeting(participantID int64) error
    GetMeetingParticipants(meetingID int64) ([]*model.MeetingParticipant, error)
    GetParticipantByID(id int64) (*model.MeetingParticipant, error)
}
```

**Features:**
- Meeting CRUD operations
- Meeting lifecycle management (active, ended)
- Invitation code generation and validation
- Meeting participant management
- Maximum participant limits
- Invitation usage tracking and expiration

**Implementation:** `internal/service/meeting_service.go`

### 3. ChatService

**Interface:**
```go
type ChatService interface {
    SendMessage(meetingID int64, senderUserID int64, messageType string, content string) (*model.ChatMessage, error)
    GetMessages(meetingID int64, limit int, beforeID int64) ([]*model.ChatMessage, error)
    DeleteMessage(messageID int64) error
}
```

**Features:**
- Send chat messages in meetings
- Retrieve message history with pagination
- Soft delete messages (marked as deleted)
- Message validation

**Implementation:** `internal/service/chat_service.go`

### 4. RecordingService

**Interface:**
```go
type RecordingService interface {
    CreateRecording(meetingID int64, fileURL string, fileSize int64, duration int, createdBy int64) (*model.Recording, error)
    GetRecordings(meetingID int64) ([]*model.Recording, error)
    GetRecordingByID(id int64) (*model.Recording, error)
    UpdateRecording(id int64, fileURL string, fileSize int64, duration int) (*model.Recording, error)
    DeleteRecording(id int64) error
}
```

**Features:**
- Recording creation and management
- Recording metadata storage
- Recording availability tracking
- Recording deletion

**Implementation:** `internal/service/chat_service.go`

## Error Handling

Common errors defined in `internal/service/errors.go`:

```go
ErrUserNotFound       - User does not exist
ErrInvalidEmail       - Email format is invalid
ErrInvalidUsername    - Username format is invalid or too short/long
ErrWeakPassword       - Password does not meet minimum requirements
ErrUserAlreadyExists  - Username or email already in use
ErrInvalidPassword    - Password authentication failed
ErrMeetingNotFound    - Meeting does not exist
ErrInvalidInviteCode  - Invitation code is invalid
ErrInviteCodeExpired  - Invitation code has expired
ErrMeetingNotActive   - Meeting is not active
```

## Validation Rules

### Username
- Minimum length: 3 characters
- Maximum length: 50 characters
- Allowed characters: alphanumeric and underscore

### Email
- Must match standard email format
- Maximum length: 100 characters

### Password
- Minimum length: 6 characters
- Uses SHA256 hashing for storage

### Meeting Title
- Cannot be empty
- Maximum length: 200 characters

### Invitation Code
- Auto-generated 8-character random string
- Uppercase letters and numbers

## Service Factory

The `ServiceFactory` provides centralized access to all services:

```go
type ServiceFactory struct {
    UserService      UserService
    MeetingService   MeetingService
    ChatService      ChatService
    RecordingService RecordingService
}

// Initialize
services := service.NewServiceFactory(database)
```

## Integration Points

- **User Service:** Validates user credentials, manages user profiles
- **Meeting Service:** Creates meetings, manages invitations and participants
- **Chat Service:** Handles in-meeting communication
- **Recording Service:** Manages meeting recordings

## Future Enhancements

- [ ] Advanced user authentication (OAuth2, JWT tokens)
- [ ] Role-based access control (RBAC)
- [ ] Meeting recording status tracking
- [ ] Message search and filtering
- [ ] User presence and activity tracking
- [ ] Meeting scheduling and reminders
- [ ] Permission-based operations
