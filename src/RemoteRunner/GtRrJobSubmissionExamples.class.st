Class {
	#name : #GtRrJobSubmissionExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #RemoteRunner
}

{ #category : #examples }
GtRrJobSubmissionExamples >> curtailedSubmissionTerminatesJob [
	"Demonstrate that an error raised while the tasks of a job are being submitted reaches the caller of #submitJob:, and terminates the job with the error's message as its error details"
	<gtExample>
	<return: #GtRrTasksJob>
	| remoteRunner job jobCompleted submissionError |
	jobCompleted := Semaphore new.
	job := GtRrTasksJob
				tasks: (GtRrExamplesGatingTasks withAll: self twoScriptTasks
						afterFirst: [self error: self submissionErrorMessage]).
	job
		when: GtRrJobCompletedAnnouncement
		do: [:ann | jobCompleted signal]
		for: self.
	remoteRunner := GtRrJobNotificationExamples new simpleInImageRunner.
	remoteRunner start.
	
	[submissionError := 
			[remoteRunner submitJob: job.
			nil] on: Error do: [:ex | ex return: ex].
	self assert: submissionError isNotNil
		description: 'The submission error didn''t reach the caller'.
	self assert: submissionError messageText
		equals: self submissionErrorMessage.
	self
		waitOn: jobCompleted
		for: 10
		description: 'Job wasn''t terminated in time'.
	self assert: job isCancelled.
	self assert: job errorDetails errorMessage
		equals: self submissionErrorMessage.
	remoteRunner critical: 
			[self deny: (remoteRunner currentlyExecutingJobs includesKey: job jobId).
			self assert: (remoteRunner currentlyExecutingTasks
						allSatisfy: [:each | each jobId ~= job jobId]).
			self assert: remoteRunner taskQueue isEmpty]]
			ensure: [remoteRunner stop].
	^job
]

{ #category : #examples }
GtRrJobSubmissionExamples >> noEarlyCompletionWhileSubmittingTasks [
	"Demonstrate that a job whose submitted tasks have all completed isn't completed while its remaining tasks are still being submitted.
	The submission is paused after the first task, the in-image worker is only started then, so that it completes the first task while the second isn't submitted."
	<gtExample>
	<return: #GtRrTasksJob>
	| remoteRunner tasks job submissionPaused resumeSubmission taskCompleted jobCompleted submissionProcess |
	tasks := self twoScriptTasks.
	submissionPaused := Semaphore new.
	resumeSubmission := Semaphore new.
	taskCompleted := Semaphore new.
	jobCompleted := Semaphore new.
	job := GtRrTasksJob tasks: (GtRrExamplesGatingTasks withAll: tasks
						afterFirst: 
							[submissionPaused signal.
							self
								waitOn: resumeSubmission
								for: 10
								description: 'Submission wasn''t resumed in time']).
	job
		when: GtRrJobCompletedAnnouncement
		do: [:ann | jobCompleted signal]
		for: self.
	remoteRunner := GtRrJobNotificationExamples new simpleInImageRunner.
	remoteRunner
		when: GtRrTaskCompletedAnnouncement
		do: [:ann | taskCompleted signal]
		for: self.
	remoteRunner start.
	
	[submissionProcess := [remoteRunner submitJob: job]
				forkNamed: 'GtRrJobSubmissionExamples submission'.
	self
		waitOn: submissionPaused
		for: 10
		description: 'Submission didn''t pause in time'.
	self assert: remoteRunner taskQueue size equals: 1.
	remoteRunner managerStartupAndShutdown startInImageWorker.
	self
		waitOn: taskCompleted
		for: 10
		description: 'First task didn''t complete in time'.
	"The job completion is checked in the same critical section that announces the task completion"
	remoteRunner critical: 
			[self assert: (remoteRunner currentlyExecutingJobs includesKey: job jobId).
			self assert: (remoteRunner currentlyExecutingJobs at: job jobId)
						isSubmittingTasks].
	self assert: job isStarted.
	self assert: tasks first result equals: 7.
	self assert: tasks second result isNil.
	resumeSubmission signal.
	self
		waitOn: jobCompleted
		for: 10
		description: 'Job didn''t complete in time'.
	self assert: job isFinished.
	self deny: job isCancelled.
	self assert: job errorDetails isNil.
	self assert: (tasks collect: [:each | each result]) equals: #(7 11).
	remoteRunner critical: 
			[self deny: (remoteRunner currentlyExecutingJobs includesKey: job jobId)]]
			ensure: 
				[resumeSubmission signal.
				submissionProcess ifNotNil: [:aProcess | aProcess terminate].
				remoteRunner stop].
	^job
]

{ #category : #'private - accessing' }
GtRrJobSubmissionExamples >> submissionErrorMessage [
	^'Example task submission failure'
]

{ #category : #'private - helpers' }
GtRrJobSubmissionExamples >> twoScriptTasks [
	^
	{GtRrScriptTask script: '3 + 4'.
	GtRrScriptTask script: '5 + 6'}
]

{ #category : #semaphores }
GtRrJobSubmissionExamples >> waitOn: aSemaphore for: anInteger description: descriptionString [
	(aSemaphore waitTimeoutSeconds: anInteger)
		ifTrue: [self error: descriptionString]
]
