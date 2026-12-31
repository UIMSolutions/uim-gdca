module uim.gdc.cloudstorage.application.dtos.requests;

struct CreateBucketRequest {
    string name;
    string location = "EU";
    string storageClass = "STANDARD";
}

struct UploadObjectRequest {
    string objectName;
    string contentType = "application/octet-stream";
    string payload;
}

struct LoginRequest {
    string tenant;
    string username;
    string password;
}

struct ChangePasswordRequest {
    string currentPassword;
    string newPassword;
}

struct ResetPasswordRequest {
    string password;
}

struct UpdateProfileRequest {
    string displayName;
    string email;
}

struct UpdateSettingsRequest {
    string language;
    string theme;
    bool notificationsEnabled;
}

struct CreateUserRequest {
    string username;
    string displayName;
    string email;
    string password;
    string[] roleIds;
}

struct UpdateUserRequest {
    string displayName;
    string email;
    string[] roleIds;
    bool active;
}

/// Used for both creating and replacing a role.
struct RoleRequest {
    string name;
    string description;
    string[] permissions;
}

struct CreateTenantRequest {
    string name;
    string displayName;
    string adminUsername = "admin";
    string adminPassword;
}

struct UpdateTenantRequest {
    string displayName;
    bool active;
}
