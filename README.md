# Procrastination Load Balancer

A smart contract system that routes tasks to your future self with fairness, retries, and burnout prevention mechanisms.

## Overview

The Procrastination Load Balancer is a blockchain-based task management system designed to help individuals manage their workload by intelligently distributing tasks across time. It uses deadline-aware scheduling, task friction reduction, and burnout prevention to ensure sustainable productivity.

## Core Concepts

### Task Routing
Tasks are assigned to future time slots based on urgency, complexity, and your current capacity. The system acts as a load balancer for your personal productivity.

### Fairness and Retries
Failed tasks are automatically rescheduled using exponential backoff strategies, ensuring no task falls through the cracks while preventing overwhelming retries.

### Burnout Prevention
The system monitors task density and completion rates, automatically triggering circuit breakers when overload risk is detected.

## Smart Contracts

### 1. Deadline-Aware Scheduler
Prioritizes tasks as deadlines approach using exponential backoff mechanisms. Tasks gain priority weight as their deadlines near, ensuring critical items receive attention.

**Key Features:**
- Dynamic priority calculation based on time-to-deadline
- Exponential backoff for failed task attempts
- Automatic rescheduling with adjusted priorities

### 2. Friction Reducer
Automatically splits large, intimidating tasks into manageable 5-minute subtasks, reducing the psychological barrier to starting work.

**Key Features:**
- Task decomposition engine
- 5-minute time-boxing for subtasks
- Progress tracking across subtask completion
- Automatic parent task completion upon subtask fulfillment

### 3. Failure Circuit Breaker
Monitors system health and prevents task assignment when burnout risk exceeds safe thresholds, protecting users from overcommitment.

**Key Features:**
- Real-time burnout risk calculation
- Configurable threshold management
- Automatic task queue pausing
- Recovery monitoring and circuit restoration

## Architecture

The system operates on the Stacks blockchain using Clarity smart contracts. Each contract functions independently without cross-contract calls, ensuring simplicity and reliability.

### Data Flow
1. Tasks are submitted to the scheduler with deadlines and complexity estimates
2. The scheduler assigns priority weights and time slots
3. The friction reducer decomposes complex tasks if needed
4. The circuit breaker monitors overall load and can halt new assignments
5. Tasks are retrieved by users at scheduled times
6. Completion or failure triggers automatic rescheduling logic

## Use Cases

- **Student Assignment Management**: Balance multiple coursework deadlines with automatic prioritization
- **Freelancer Project Tracking**: Manage client deliverables with burnout prevention
- **Personal Goal Setting**: Break down large goals into actionable daily tasks
- **Team Coordination**: Distribute work fairly across time with visibility into capacity

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest with Clarinet SDK

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Stacks wallet for contract deployment

### Development Setup
```bash
# Check contract syntax
clarinet check

# Run tests
npm test

# Start local development environment
clarinet integrate
```

## Contract Interactions

### Scheduling a Task
Tasks are added with a deadline, description, and estimated effort. The scheduler automatically assigns priority.

### Retrieving Tasks
Query your task queue to see what's scheduled for the current time window, ordered by priority.

### Completing Tasks
Mark tasks as complete to update your success metrics and prevent rescheduling.

### Checking Circuit Breaker Status
Query the circuit breaker to see your current burnout risk level and whether new task assignment is paused.

## Security Considerations

- All contracts use the `tx-sender` principal for authentication
- No external dependencies or trait requirements
- Read-only functions for safe state inspection
- Input validation on all public functions

## Future Enhancements

- Social accountability features
- Team load balancing
- Integration with calendar systems
- Machine learning-based priority optimization
- Reward mechanisms for consistent completion

## License

MIT License - Feel free to use and modify for your productivity needs.

## Contributing

Contributions welcome! Please ensure all contracts pass `clarinet check` before submitting pull requests.

## Support

For issues, questions, or feature requests, please open an issue on GitHub.
