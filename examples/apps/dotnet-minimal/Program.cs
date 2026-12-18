var app = WebApplication.CreateBuilder(args).Build();

app.MapGet("/health", () => Results.Ok(new { status = "UP" }));
app.MapGet("/", () => "Hello from .NET");

app.Run();
