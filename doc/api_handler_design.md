# API Handler Layer Design

## Overview

The Handler Layer is responsible for processing HTTP requests, validating input, calling appropriate services, and returning formatted responses. It acts as the bridge between HTTP clients and the business logic layer.

## Architecture

```
HTTP Client
    ↓
Router (Route Mapping)
    ↓
Handler (Request Processing)
    ↓
Service (Business Logic)
    ↓
Repository (Data Access)
    ↓
Database
```

## Implemented Handlers

### 1. UserHandler

**Location:** `internal/handler/user_handler.go`

**Endpoints:**

#### Register User
- **Endpoint:** `POST /api/v1/users/register`
- **Request:**
```json
{
  "username": "john_doe",
  "email": "john@example.com",
  "password": "password123",
  "nickname": "John Doe"
}
```
- **Response (201 Created):**
```json
{
  "code": 200,
  "message": "User registered successfully",
  "data": {
    "id": 1,
    "username": "john_doe",
    "email": "john@example.com",
    "nickname": "John Doe"
  }
}
```

#### Login
- **Endpoint:** `POST /api/v1/users/login`
- **Request:**
```json
{
  "username": "john_doe",
  "password": "password123"
}
```
- **Response (200 OK):**
```json
{
  "code": 200,
  "message": "Login successful",
  "data": {
    "id": 1,
    "username": "john_doe",
    "email": "john@example.com",
    "nickname": "John Doe"
  }
}
```

#### Get User Profile
- **Endpoint:** `GET /api/v1/users/:id`
- **Response (200 OK):**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "id": 1,
    "username": "john_doe",
    "email": "john@example.com",
    "nickname": "John Doe"
  }
}
```

## API Routes

### User Routes
- `POST /api/v1/users/register` - Register new user
- `POST /api/v1/users/login` - User login
- `GET /api/v1/users/:id` - Get user profile

### Meeting Routes
- `GET /api/v1/meetings` - List all meetings
- `POST /api/v1/meetings` - Create new meeting
- `GET /api/v1/meetings/:id` - Get meeting details
- `POST /api/v1/meetings/:id/invitations` - Create invitation
- `POST /api/v1/meetings/:id/join` - Join meeting
- `GET /api/v1/meetings/:id/participants` - Get participants

### Chat Routes
- `POST /api/v1/meetings/:id/messages` - Send message
- `GET /api/v1/meetings/:id/messages` - Get messages
- `DELETE /api/v1/meetings/:id/messages/:messageId` - Delete message

## Request/Response Format

### Success Response
```json
{
  "code": 200,
  "message": "success|operation-specific message",
  "data": {}
}
```

### Error Response
```json
{
  "error": "error message"
}
```

## HTTP Status Codes

- **201 Created** - Resource created successfully
- **200 OK** - Request successful
- **400 Bad Request** - Invalid request parameters or business logic error
- **401 Unauthorized** - Authentication failed
- **404 Not Found** - Resource not found
- **500 Internal Server Error** - Server error

## Validation

### Input Validation
- **Username:** 3-50 characters, alphanumeric + underscore
- **Email:** Valid email format
- **Password:** Minimum 6 characters
- **Meeting Title:** Maximum 200 characters

### Binding Validation (Gin)
Uses Gin's binding tags for automatic validation:
- `required` - Field is required
- `min=X` - Minimum length
- `max=X` - Maximum length
- `email` - Valid email format

## Error Handling

Errors from the service layer are caught and returned as HTTP error responses:

```go
if err != nil {
    c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
    return
}
```

## Future Enhancements

- [ ] JWT token-based authentication
- [ ] Middleware for request logging
- [ ] Rate limiting
- [ ] CORS support
- [ ] Request/Response logging
- [ ] Error tracking (Sentry)
- [ ] API documentation (Swagger/OpenAPI)
- [ ] Request timeout handling
- [ ] Input sanitization

## Testing

### Example: Register User
```bash
curl -X POST http://localhost:8080/api/v1/users/register \
  -H "Content-Type: application/json" \
  -d '{
    "username": "newuser",
    "email": "newuser@example.com",
    "password": "password123",
    "nickname": "New User"
  }'
```

### Example: Login
```bash
curl -X POST http://localhost:8080/api/v1/users/login \
  -H "Content-Type: application/json" \
  -d '{
    "username": "newuser",
    "password": "password123"
  }'
```

### Example: Get User Profile
```bash
curl -X GET http://localhost:8080/api/v1/users/1
```
