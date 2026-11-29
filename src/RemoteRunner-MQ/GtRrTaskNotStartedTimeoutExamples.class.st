Class {
	#name : #GtRrTaskNotStartedTimeoutExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#instVars : [
		'remoteRunner'
	],
	#category : #'RemoteRunner-MQ'
}

{ #category : #private }
GtRrTaskNotStartedTimeoutExamples >> addExecutingTaskContext: aGtRrTaskContext [
	"Register the supplied task context as dispatched to the task queue"
	| runner |
	runner := aGtRrTaskContext remoteRunner.
	runner critical: [runner addCurrentlyExecutingTask: aGtRrTaskContext]
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> defaultNotStartedTimeout [
	"The default not-started timeout is the MQ message time-to-live plus a grace period"
	<gtExample>
	<return: #Duration>
	| timeout |
	timeout := GtRrTaskNotStartedTimeout notStartedTimeout.
	self assert: timeout
		equals: GtRrStompMqProcessor messageTtl milliSeconds + 10 minutes.
	^timeout
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> finishedOnceStarted [
	"A not-started timeout is finished as soon as its task has started, and the timeout manager then drops it"
	<gtExample>
	<return: #GtRrTaskNotStartedTimeout>
	| jobContext taskContext dispatchTime notStartedTimeout timeoutManager |
	jobContext := self
				startedJobContextFor: (GtRrTasksJob new tasks: {GtRrExampleValueTask new}).
	taskContext := jobContext taskContexts first.
	self addExecutingTaskContext: taskContext.
	dispatchTime := DateAndTime now.
	notStartedTimeout := GtRrTaskNotStartedTimeout taskContext: taskContext
				dispatchedAt: dispatchTime.
	self assert: notStartedTimeout contextTimeoutTime
		equals: dispatchTime + GtRrTaskNotStartedTimeout notStartedTimeout.
	self deny: notStartedTimeout isFinished.
	timeoutManager := jobContext remoteRunner timeoutManager.
	jobContext remoteRunner
		critical: [timeoutManager addContext: notStartedTimeout].
	self assert: timeoutManager contextsForProcessing isEmpty.
	self assert: timeoutManager size equals: 1.
	taskContext task markTaskStarted.
	self assert: notStartedTimeout isFinished.
	self assert: timeoutManager contextsForProcessing isEmpty.
	self assert: timeoutManager size equals: 0.
	^notStartedTimeout
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> finishedTaskSurvivesJobTimeout [
	"When a job times out, a completed task keeps its result and only the task that never started is failed"
	<gtExample>
	<return: #GtRrTasksJob>
	| completedTask notStartedTask job jobContext runner completedContext notStartedContext |
	completedTask := GtRrExampleValueTask new.
	notStartedTask := GtRrExampleValueTask new.
	job := GtRrTasksJob new tasks: 
					{completedTask.
					notStartedTask}.
	job jobTimeout: 1 minute.
	jobContext := self startedJobContextFor: job.
	runner := jobContext remoteRunner.
	completedContext := jobContext taskContexts
				detect: [:each | each task == completedTask].
	notStartedContext := jobContext taskContexts
				detect: [:each | each task == notStartedTask].
	self addExecutingTaskContext: completedContext.
	self addExecutingTaskContext: notStartedContext.
	completedTask markTaskStarted.
	runner
		taskDone: completedContext taskContextId
		workerId: nil
		jobId: job jobId
		taskId: completedContext taskId
		executionData: GtRrWorkerExecutionData new
		result: 42.
	self assert: completedTask state equals: #completed.
	jobContext timeoutContext.
	self assert: runner currentlyExecutingTasks isEmpty.
	self assert: runner currentlyExecutingJobs isEmpty.
	self assert: job errorDetails errorMessage
		equals: 'Job exceeded time limit'.
	self assert: completedTask state equals: #completed.
	self assert: completedTask result equals: 42.
	self deny: completedTask hasErrors.
	self assert: notStartedTask hasErrors.
	self assert: notStartedTask errorDetails errorMessage
		equals: 'RemoteRunner forced termination'.
	^job
]

{ #category : #private }
GtRrTaskNotStartedTimeoutExamples >> mqRunner [
	"Answer a GtRemoteRunnerMq that talks to a GtRrExamplesMqServerRecorder instead of a broker.
	The runner is not started, the caller must stop its timeout manager, see #stopMqRunner"
	remoteRunner := GtRemoteRunnerMq new.
	remoteRunner
		managerStartupAndShutdown: GtRrManualManagerStartupAndShutdown new;
		server: GtRrExamplesMqServerRecorder new.
	^remoteRunner
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> mqRunnerFailsNotStartedTask [
	"A task submitted to an MQ runner with no job timeout gets a not-started timeout.
	When it expires the task fails with its own message and, with no registered workers, isn't retried."
	<gtExample>
	<after: #stopMqRunner>
	<return: #GtRrTasksJob>
	| runner server timeoutManager task job notStartedTimeout |
	GtRrTaskNotStartedTimeout notStartedTimeout: 3 seconds.
	runner := self mqRunner.
	server := runner server.
	timeoutManager := runner timeoutManager.
	task := GtRrExampleValueTask new.
	job := GtRrTasksJob new tasks: {task}.
	runner submitJob: job.
	"Drive the timeout from the example, not from the scheduled check"
	runner stopTimeoutManager.
	self assert: server sentTaskContexts size equals: 1.
	self assert: timeoutManager size equals: 1.
	notStartedTimeout := timeoutManager contexts first.
	self assert: notStartedTimeout taskContext task identicalTo: task.
	self waitUntilExpired: notStartedTimeout.
	self assert: timeoutManager contextsForProcessing asArray
		equals: {notStartedTimeout}.
	notStartedTimeout timeoutContext.
	self assert: runner currentlyExecutingTasks isEmpty.
	self assert: runner currentlyExecutingJobs isEmpty.
	self assert: server sentTaskContextsFirst isEmpty.
	self assert: task hasErrors.
	self assert: task errorDetails errorMessage
		equals: 'Task not started within ' , 3 seconds printString.
	self assert: job isFinished.
	^job
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> mqRunnerJobTimeoutFirst [
	"When the job times out before the not-started deadline, no not-started timeout is registered and the job timeout ends the job"
	<gtExample>
	<after: #stopMqRunner>
	<return: #GtRrTasksJob>
	| runner server timeoutManager task job jobContext |
	runner := self mqRunner.
	server := runner server.
	timeoutManager := runner timeoutManager.
	task := GtRrExampleValueTask new.
	job := GtRrTasksJob new tasks: {task}.
	job jobTimeout: 3 seconds.
	runner submitJob: job.
	"Drive the timeout from the example, not from the scheduled check"
	runner stopTimeoutManager.
	jobContext := runner currentlyExecutingJobs at: job jobId.
	self assert: server sentTaskContexts size equals: 1.
	self assert: timeoutManager contexts asArray equals: {jobContext}.
	self waitUntilExpired: jobContext.
	self assert: timeoutManager contextsForProcessing asArray
		equals: {jobContext}.
	jobContext timeoutContext.
	self assert: runner currentlyExecutingTasks isEmpty.
	self assert: runner currentlyExecutingJobs isEmpty.
	self assert: job errorDetails errorMessage
		equals: 'Job exceeded time limit'.
	self assert: task hasErrors.
	self assert: task errorDetails errorMessage
		equals: 'RemoteRunner forced termination'.
	^job
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> mqRunnerRetriesNotStartedTask [
	"With a retry strategy and a registered worker, a task that wasn't started in time is sent to the front of the queue again and gets a new not-started timeout"
	<gtExample>
	<after: #stopMqRunner>
	<return: #GtRrTasksJob>
	| runner server timeoutManager task job notStartedTimeout retryContext |
	GtRrTaskNotStartedTimeout notStartedTimeout: 3 seconds.
	runner := self mqRunner.
	server := runner server.
	timeoutManager := runner timeoutManager.
	task := GtRrExampleValueTask new.
	task retryStrategy: GtRrTaskFixedRetry new.
	job := GtRrTasksJob new tasks: {task}.
	runner submitJob: job.
	"Drive the timeout from the example, not from the scheduled check"
	runner stopTimeoutManager.
	notStartedTimeout := timeoutManager contexts first.
	runner
		registerWorkerWithDetails: 
			{#id -> 'notStartedWorker'.
			#workerIpAddress -> '127.0.0.1'}
					asDictionary
		controlChannelAvailable: false.
	self waitUntilExpired: notStartedTimeout.
	self assert: timeoutManager contextsForProcessing asArray
		equals: {notStartedTimeout}.
	notStartedTimeout timeoutContext.
	runner stopTimeoutManager.
	self assert: server sentTaskContexts size equals: 1.
	self assert: server sentTaskContextsFirst size equals: 1.
	self assert: runner currentlyExecutingTasks size equals: 1.
	retryContext := runner currentlyExecutingTasks anyOne.
	self deny: retryContext identicalTo: notStartedTimeout taskContext.
	self assert: retryContext isNotStarted.
	self assert: server sentTaskContextsFirst first taskContextId
		equals: retryContext taskContextId.
	self assert: timeoutManager size equals: 1.
	self assert: timeoutManager contexts first taskContext
		identicalTo: retryContext.
	self deny: job isFinished.
	runner
		taskDone: retryContext taskContextId
		workerId: 'notStartedWorker'
		jobId: job jobId
		taskId: retryContext taskId
		executionData: GtRrWorkerExecutionData new
		result: 42.
	self assert: job isFinished.
	self assert: retryContext task result equals: 42.
	self assert: timeoutManager contexts first isFinished.
	^job
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> needsNotStartedTimeout [
	"A task only needs a not-started timeout if its job has no timeout, or the job times out after the not-started deadline"
	<gtExample>
	<return: #Array>
	| deadline taskContextFor noJobTimeout laterJobTimeout earlierJobTimeout |
	deadline := DateAndTime now + 3 hours.
	taskContextFor :=
			[:jobTimeout |
			| job |
			job := GtRrTasksJob new tasks: {GtRrExampleValueTask new}.
			job jobTimeout: jobTimeout.
			(self startedJobContextFor: job) taskContexts first].
	noJobTimeout := taskContextFor value: nil.
	self assert: noJobTimeout jobContext jobTimeoutTime isNil.
	self assert: (noJobTimeout needsNotStartedTimeoutBefore: deadline).
	laterJobTimeout := taskContextFor value: 4 hours.
	self assert: (laterJobTimeout needsNotStartedTimeoutBefore: deadline).
	earlierJobTimeout := taskContextFor value: 1 hour.
	self deny: (earlierJobTimeout needsNotStartedTimeoutBefore: deadline).
	^
	{noJobTimeout.
	laterJobTimeout.
	earlierJobTimeout}
]

{ #category : #private }
GtRrTaskNotStartedTimeoutExamples >> restoreNotStartedTimeout [
	GtRrTaskNotStartedTimeout notStartedTimeout: nil
]

{ #category : #private }
GtRrTaskNotStartedTimeoutExamples >> startedJobContextFor: aGtRrJob [
	"Answer a started GtRrJobContext for the supplied job on a new in-image runner without workers"
	| runner jobContext |
	runner := GtRemoteRunner new.
	jobContext := (GtRrJobContext new)
				remoteRunner: runner;
				job: aGtRrJob.
	runner critical: 
			[runner currentlyExecutingJobs at: aGtRrJob jobId put: jobContext.
			jobContext markJobStarted].
	^jobContext
]

{ #category : #private }
GtRrTaskNotStartedTimeoutExamples >> stopMqRunner [
	"Remove the runner's scheduled timeout check and restore the default not-started timeout"
	remoteRunner ifNotNil: [:runner | runner stopTimeoutManager].
	self restoreNotStartedTimeout
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> timeoutFailsNotStartedTask [
	"A task that hasn't started by its deadline is failed with its own message.
	With no registered workers it isn't retried, and the job completes."
	<gtExample>
	<after: #restoreNotStartedTimeout>
	<return: #GtRrTasksJob>
	| task job jobContext runner taskContext notStartedTimeout timeoutManager |
	GtRrTaskNotStartedTimeout notStartedTimeout: 1 second.
	task := GtRrExampleValueTask new.
	job := GtRrTasksJob new tasks: {task}.
	jobContext := self startedJobContextFor: job.
	runner := jobContext remoteRunner.
	taskContext := jobContext taskContexts first.
	self addExecutingTaskContext: taskContext.
	notStartedTimeout := GtRrTaskNotStartedTimeout taskContext: taskContext
				dispatchedAt: DateAndTime now - 1 minute.
	timeoutManager := runner timeoutManager.
	runner critical: [timeoutManager addContext: notStartedTimeout].
	self assert: timeoutManager contextsForProcessing asArray
		equals: {notStartedTimeout}.
	notStartedTimeout timeoutContext.
	self assert: runner currentlyExecutingTasks isEmpty.
	self assert: runner currentlyExecutingJobs isEmpty.
	self assert: task hasErrors.
	self assert: task errorDetails errorMessage
		equals: 'Task not started within ' , 1 second printString.
	self assert: job results size equals: 1.
	self assert: job isFinished.
	^job
]

{ #category : #examples }
GtRrTaskNotStartedTimeoutExamples >> timeoutIgnoresStartedTask [
	"A task that has started before the not-started timeout fires is left alone"
	<gtExample>
	<return: #GtRrTasksJob>
	| task job jobContext runner taskContext notStartedTimeout |
	task := GtRrExampleValueTask new.
	job := GtRrTasksJob new tasks: {task}.
	jobContext := self startedJobContextFor: job.
	runner := jobContext remoteRunner.
	taskContext := jobContext taskContexts first.
	self addExecutingTaskContext: taskContext.
	notStartedTimeout := GtRrTaskNotStartedTimeout taskContext: taskContext
				dispatchedAt: DateAndTime now - 1 day.
	task markTaskStarted.
	notStartedTimeout timeoutContext.
	self assert: (runner currentlyExecutingTasks
				includesKey: taskContext taskContextId).
	self assert: task state equals: #started.
	self deny: task hasErrors.
	self deny: job isFinished.
	^job
]

{ #category : #private }
GtRrTaskNotStartedTimeoutExamples >> waitUntilExpired: aGtRrContext [
	[DateAndTime now <= aGtRrContext contextTimeoutTime]
		whileTrue: [50 milliSeconds wait]
]
