package main

import (
	"fmt"
	"log"

	"github.com/google/uuid"

	"meeting-app/internal/app"
	"meeting-app/internal/model"
)

func main() {
	database, err := app.InitDatabase()
	if err != nil {
		log.Fatalf("Failed to initialize database: %v", err)
	}
	defer database.Close()

	fmt.Println("\n========== Database Connection Test ==========")
	fmt.Println("✓ Database connected successfully")
	fmt.Println("✓ All repositories initialized")
	fmt.Println()

	testUserRepository(database)
	testMeetingRepository(database)

	fmt.Println("\n========== All Tests Completed ==========")
}

func testUserRepository(db *app.Database) {
	fmt.Println("========== Testing User Repository ==========")

	user := &model.User{
		Username:     "testuser",
		Email:        "test@example.com",
		PasswordHash: "hashed_password",
		Nickname:     "Test User",
		AvatarURL:    "https://example.com/avatar.jpg",
		IsActive:     true,
	}

	err := db.UserRepository.Create(user)
	if err != nil {
		fmt.Printf("✗ Failed to create user: %v\n", err)
		return
	}
	fmt.Printf("✓ Created user with ID: %d\n", user.ID)

	retrievedUser, err := db.UserRepository.GetByID(user.ID)
	if err != nil {
		fmt.Printf("✗ Failed to get user: %v\n", err)
		return
	}
	fmt.Printf("✓ Retrieved user: %s (%s)\n", retrievedUser.Username, retrievedUser.Email)

	userByUsername, err := db.UserRepository.GetByUsername("testuser")
	if err != nil {
		fmt.Printf("✗ Failed to get user by username: %v\n", err)
		return
	}
	fmt.Printf("✓ Found user by username: %s\n", userByUsername.Username)

	err = db.UserRepository.UpdateLastLogin(user.ID)
	if err != nil {
		fmt.Printf("✗ Failed to update last login: %v\n", err)
		return
	}
	fmt.Println("✓ Updated last login time")
}

func testMeetingRepository(db *app.Database) {
	fmt.Println("\n========== Testing Meeting Repository ==========")

	user := &model.User{
		Username:     "hostuser",
		Email:        "host@example.com",
		PasswordHash: "hashed_password",
		Nickname:     "Host User",
		IsActive:     true,
	}
	err := db.UserRepository.Create(user)
	if err != nil {
		fmt.Printf("✗ Failed to create host user: %v\n", err)
		return
	}

	meeting := &model.Meeting{
		Title:           "Test Meeting",
		Description:     "This is a test meeting",
		HostUserID:      user.ID,
		MaxParticipants: 100,
		IsActive:        true,
	}
	meeting.SetMeetingIDUUID(uuid.New())

	err = db.MeetingRepository.CreateMeeting(meeting)
	if err != nil {
		fmt.Printf("✗ Failed to create meeting: %v\n", err)
		return
	}
	fmt.Printf("✓ Created meeting with ID: %d (MeetingID: %s)\n", meeting.ID, meeting.MeetingID)

	retrievedMeeting, err := db.MeetingRepository.GetMeetingByID(meeting.ID)
	if err != nil {
		fmt.Printf("✗ Failed to get meeting: %v\n", err)
		return
	}
	fmt.Printf("✓ Retrieved meeting: %s\n", retrievedMeeting.Title)

	invitation := &model.Invitation{
		MeetingID:  meeting.ID,
		InviteCode: "INVITE_TEST_123",
		MaxUses:    10,
		CreatedBy:  user.ID,
	}

	err = db.MeetingRepository.CreateInvitation(invitation)
	if err != nil {
		fmt.Printf("✗ Failed to create invitation: %v\n", err)
		return
	}
	fmt.Printf("✓ Created invitation with code: %s\n", invitation.InviteCode)

	retrievedInvitation, err := db.MeetingRepository.GetInvitationByCode("INVITE_TEST_123")
	if err != nil {
		fmt.Printf("✗ Failed to get invitation: %v\n", err)
		return
	}
	fmt.Printf("✓ Retrieved invitation: %s\n", retrievedInvitation.InviteCode)

	participant := &model.MeetingParticipant{
		MeetingID: meeting.ID,
		UserID:    user.ID,
		Role:      "host",
		IsActive:  true,
	}

	err = db.MeetingRepository.AddParticipant(participant)
	if err != nil {
		fmt.Printf("✗ Failed to add participant: %v\n", err)
		return
	}
	fmt.Printf("✓ Added participant with ID: %d\n", participant.ID)

	participants, err := db.MeetingRepository.GetParticipants(meeting.ID)
	if err != nil {
		fmt.Printf("✗ Failed to get participants: %v\n", err)
		return
	}
	fmt.Printf("✓ Retrieved %d participants\n", len(participants))
}
