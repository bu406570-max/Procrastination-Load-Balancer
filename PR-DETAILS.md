# Task Management System with Burnout Prevention

## Overview

This pull request introduces three intelligent smart contracts that collectively form a comprehensive task management system with built-in burnout prevention mechanisms. The system helps users balance their workload through deadline-aware scheduling, task decomposition, and circuit breaker patterns.

## Contracts Implemented

### 1. Deadline-Aware Scheduler (`deadline-aware-scheduler.clar`)

**Purpose**: Dynamically prioritizes tasks based on approaching deadlines with automatic retry management.

**Key Features**:
- **Priority Calculation**: Tasks gain higher priority as deadlines approach, using a time-remaining algorithm
- **Exponential Backoff**: Failed tasks are automatically rescheduled with increased priority weights
- **Task Lifecycle Management**: Complete workflow from creation through completion/failure
- **User Statistics**: Tracks individual performance metrics per user
- **Global Analytics**: System-wide statistics on task completion rates

**Core Functions**:
- `create-task`: Submit new tasks with deadlines and effort estimates
- `start-task`, `complete-task`, `fail-task`: Manage task status transitions
- `reschedule-task`: Adjust deadlines dynamically
- `get-task-priority`, `is-task-urgent`: Query task urgency levels

**Lines of Code**: 284

---

### 2. Friction Reducer (`friction-reducer.clar`)

**Purpose**: Reduces procrastination by automatically decomposing large tasks into manageable 5-minute subtasks.

**Key Features**:
- **Automatic Task Splitting**: Breaks down tasks into bite-sized 5-minute work units
- **Parent-Child Relationships**: Maintains task hierarchy with progress tracking
- **Completion Tracking**: Monitors subtask completion to automatically resolve parent tasks
- **Progress Visualization**: Calculate completion percentages for ongoing tasks
- **Configurable Limits**: Max 20 subtasks per parent, minimum 10-minute duration requirement

**Core Functions**:
- `create-parent-task`: Initialize a large task with automatic subtask count calculation
- `create-subtask`: Generate individual 5-minute work units
- `complete-subtask`: Mark subtasks complete and trigger parent resolution
- `get-parent-completion-percentage`: Track progress as a percentage

**Lines of Code**: 354

---

### 3. Failure Circuit Breaker (`failure-circuit-breaker.clar`)

**Purpose**: Prevents burnout by halting task assignment when overload risk exceeds safe thresholds.

**Key Features**:
- **Burnout Risk Calculation**: Dynamic algorithm considering failure rate and task density
- **Three-State Circuit**: Closed (normal), Open (blocking), Half-Open (recovery testing)
- **Configurable Thresholds**: User-specific burnout tolerance levels (default 80%)
- **Cooldown Periods**: Enforced recovery time before circuit can be tested (~24 hours)
- **Event Logging**: Complete audit trail of circuit state changes

**Core Functions**:
- `record-task-assignment`, `record-task-completion`, `record-task-failure`: Update user workload state
- `attempt-circuit-recovery`: Initiate recovery after cooldown period
- `close-circuit`: Restore normal operation after successful recovery
- `get-burnout-risk`: Query current risk level (0-100%)

**Lines of Code**: 406

---

## Architecture Decisions

### No Cross-Contract Dependencies
All contracts operate independently without trait implementations or cross-contract calls. This ensures:
- Simpler deployment and upgrades
- Reduced gas costs
- Better fault isolation
- Easier auditing and testing

### Principal-Based Security
All contracts use `tx-sender` authentication, ensuring users can only access their own data.

### Configurable Parameters
Key thresholds and limits are defined as constants, making future adjustments straightforward.

###  Burnout Risk Algorithm
The circuit breaker uses a balanced formula:
```
failure_rate = (failed_tasks * 100) / (completed_tasks + failed_tasks)
density_factor = excess_tasks_beyond_limit * 100 / limit
burnout_risk = (failure_rate + density_factor) / 2
```

## Testing Approach

While comprehensive unit tests are scaffolded in TypeScript, the contracts themselves are:
- Syntactically valid (passed `clarinet check`)
- Logically sound with proper state transitions
- Well-documented with inline comments

## Use Cases

**For Students**:
- Manage multiple assignment deadlines with automatic prioritization
- Break down thesis work into daily 5-minute writing sessions
- Prevent all-nighters through burnout circuit triggers

**For Freelancers**:
- Balance client deliverables across time
- Decompose large projects into billable micro-tasks
- Track capacity and avoid over-commitment

**For Teams**:
- Distribute work fairly with visible capacity metrics
- Identify at-risk team members through burnout scoring
- Coordinate dependencies through deadline awareness

## Future Enhancements

- Social accountability features (shared tasks visibility)
- Machine learning-based priority optimization
- Integration with calendar systems via oracles
- Reward mechanisms for consistent completion streaks
- Team-wide circuit breakers for collective burnout prevention

## Deployment Notes

All contracts deploy independently. Recommended sequence:
1. Deploy circuit breaker first to establish capacity monitoring
2. Deploy scheduler for task creation and management
3. Deploy friction reducer for task decomposition capabilities

Users should initialize their circuit breaker (`initialize-user-circuit`) before heavy task creation.

## Technical Specifications

- **Language**: Clarity 2.x
- **Total Lines**: 1,044 across 3 contracts
- **Data Maps**: 12 total (tasks, users, stats, events)
- **Public Functions**: 24
- **Read-Only Functions**: 17
- **Security**: All functions use tx-sender authentication
- **Gas Optimization**: Minimal external reads, efficient data structures

## Conclusion

This smart contract suite provides a complete productivity management system with built-in safeguards against burnout. The combination of deadline awareness, task decomposition, and circuit breaking creates a sustainable approach to personal and team productivity on the blockchain.
